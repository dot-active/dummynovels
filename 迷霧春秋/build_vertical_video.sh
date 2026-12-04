#!/usr/bin/env bash
# 《迷霧春秋》竖版宣传视频（YouTube Shorts／Instagram Reels）一键合成。
# 按「竖版宣传视频脚本.md」剪辑：图片推拉 + 旁白 + 字幕 + 音效和配乐。
#
# 素材在 迷霧春秋/videos/：
#   Gemini_Generated_Image (1).jpeg … (12).jpeg   镜头 01–12
#   01-12.wav                                       全部旁白（一条录音）
#   音效／配乐按文件名里的关键字找，没有就跳过：
#     howling-wind  风声（01、10）        drone        低沉嗡鸣（01、10）
#     bamboo-grove  琵琶配乐（02–06）     war-drum     战鼓（05）
#     bow-sound     拉弓（07）            arrow-swish  箭声，叠成箭雨（08）
#     stinger       温柔的收尾曲（11「是个姑娘」之后）
# 运行（Git Bash）：  bash 迷霧春秋/build_vertical_video.sh
# 输出：迷霧春秋/videos/迷霧春秋_竖版宣传.mp4（1080×1920，30fps）、迷霧春秋/videos/迷霧春秋_封面.jpg
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
V="$HERE/videos"
if ! command -v ffmpeg >/dev/null; then
  FF=$(ls -d "$LOCALAPPDATA"/Microsoft/WinGet/Packages/Gyan.FFmpeg*/*/bin 2>/dev/null | head -1 || true)
  [ -n "$FF" ] && export PATH="$(cygpath -u "$FF" 2>/dev/null || echo "$FF"):$PATH"
fi
command -v ffmpeg >/dev/null || { echo "找不到 ffmpeg，请先安装：winget install Gyan.FFmpeg"; exit 1; }

B="$(mktemp -d)"; trap 'rm -rf "$B"' EXIT
mkdir -p "$B/fonts"; cp /c/Windows/Fonts/msjhbd.ttc "$B/fonts/"
OUT="$V/迷霧春秋_竖版宣传.mp4"
WAV="$V/01-12.wav"; [ -f "$WAV" ] || { echo "缺少 videos/01-12.wav"; exit 1; }
f() { awk "BEGIN{printf \"%.3f\", $*}"; }
img() { echo "$V/Gemini_Generated_Image ($((10#$1))).jpeg"; }

TEMPO=1.08      # 旁白加速（1.00 = 原速）。录音停顿偏长，加快一点节奏更紧
GAP=0.6         # 同一镜头里两句之间最多停多久（秒）
GAP_LONG=0.9    # 标了 + 的句子（省略号处的停顿）最多停多久

# ---------- 镜头表 ----------
# 编号 | 推拉：起始缩放 结束缩放 中心x 中心y | 开口前留白 说完后留白 | 旁白在 01-12.wav 里的各段（起-止，秒）
# 各段是用 silencedetect 找出来的。换了录音要重新量。段前加 + 表示这里要多停一会儿。
SHOTS=(
"01 1.00 1.18 .50 .75  0.30 0.60  0.00-0.99 1.33-3.16 3.67-5.58 6.35-7.10 7.80-8.63"
"02 1.15 1.00 .50 .45  0.30 0.40  10.42-11.52 11.97-13.29"
"03 1.00 1.12 .50 .55  0.20 0.50  14.82-17.95 19.32-20.41 20.94-22.12 +23.04-24.17"
"04 1.00 1.15 .50 .45  0.20 0.40  25.66-29.74"
"05 1.00 1.12 .50 .40  0.40 0.40  31.34-34.42"
"06 1.12 1.00 .50 .50  0.20 0.40  35.88-38.25 39.52-40.70 +41.68-42.42"
"07 1.00 1.20 .30 .55  0.70 0.40  43.93-45.38"
"08 1.15 1.00 .50 .30  0.40 0.70  47.01-48.60 49.05-50.23"
"09 1.00 1.15 .45 .55  0.30 0.50  51.33-52.42 +53.06-54.29"
"10 1.00 1.15 .50 .60  0.40 0.40  56.01-59.38 59.96-60.75 +62.12-62.67 63.39-64.89"
"11 1.15 1.00 .50 .60  0.30 0.90  65.50-66.61 67.42-68.21 68.71-69.70"
"12 1.08 1.00 .50 .60  0.50 2.60  70.68-73.08 +74.11-75.60"
)
declare -A S D P E
CLIPS=()   # 旁白片段：录音起 录音止 成片里的位置
t=0
for row in "${SHOTS[@]}"; do
  set -- $row; n=$1; lead=$6; tail=$7; shift 7
  [ -f "$(img $n)" ] || { echo "缺少 $(img $n)"; exit 1; }
  S[$n]=$t; cur=$(f "$t + $lead"); prev=""; i=0
  for seg in "$@"; do
    cap=$GAP; case $seg in +*) cap=$GAP_LONG; seg=${seg#+} ;; esac
    a=${seg%-*}; b=${seg#*-}
    [ -n "$prev" ] && cur=$(awk -v g="$(f "($a - $prev) / $TEMPO")" -v c=$cap -v x=$cur 'BEGIN{printf "%.3f", x + (g<c?g:c)}')
    P[$n.$i]=$cur; E[$n.$i]=$(f "$cur + ($b - $a) / $TEMPO")
    CLIPS+=("$a $b $cur"); cur=${E[$n.$i]}; prev=$b; i=$((i+1))
  done
  D[$n]=$(f "$cur + $tail - $t"); t=$(f "$cur + $tail")
done
TOTAL=$t
echo "总长：${TOTAL} 秒"

# ---------- 字幕（ASS） ----------
# 只放旁白字幕（不另加「大字幕」，避免和旁白重复），在画面上方 26% 左右，避开平台界面。
ts() { awk -v x="$1" 'BEGIN{h=int(x/3600); m=int((x-h*3600)/60); s=x-h*3600-m*60; printf "%d:%02d:%05.2f", h, m, s}'; }
: > "$B/subs.tsv"
vs() { # 镜头 第几段 到第几段 样式 文字
  local st; st=$(f "${P[$1.$2]} - 0.10"); [ "$1.$2" = "01.0" ] && st=0   # 第一帧就要有字
  printf '%s\t%s\t%s\t%s\n' "$st" "$(f "${E[$1.$3]} + 0.30")" "$4" "$5" >> "$B/subs.tsv"; }

cat > "$B/subs.ass" <<'EOF'
[Script Info]
ScriptType: v4.00+
PlayResX: 1080
PlayResY: 1920
WrapStyle: 2
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Sub,Microsoft JhengHei,64,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,5,2,8,80,80,500,1
Style: Girl,Microsoft JhengHei,64,&H00C8C8FF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,5,2,8,80,80,500,1
Style: Title,Microsoft JhengHei,120,&H00FFFFFF,&H00FFFFFF,&H00101010,&H96000000,1,0,0,0,100,100,8,0,1,8,4,5,60,60,0,1
Style: Small,Microsoft JhengHei,56,&H0060D8F0,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,6,0,1,5,2,5,60,60,0,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
EOF
vs 01 0 1 Sub '這片林子，\N凡人進去必死，'
vs 01 2 2 Sub '仙人進去，\N也出不來。'
vs 01 3 4 Sub '可是他……\N走了進去。'
vs 02 0 1 Sub '因為林子裡，\N藏著一個人。'
vs 03 0 0 Sub '她的美貌，\N冠絕六道三界。'
vs 03 1 2 Sub '可她的父親，\N對全世界說——'
vs 03 3 3 Sub '她是個男孩。'
vs 04 0 0 Sub '因為天族，總想娶走\N阿修羅族的美人。'
vs 05 0 0 Sub '兩族積怨，\N打了整整二十年。'
vs 06 0 0 Sub '她扮成男子，\N走上戰場。'
vs 06 1 2 Sub '她要的不是贏……\N是停。'
vs 07 0 0 Sub '她只射了兩支箭。'
vs 08 0 1 Sub '整支天族大軍，\N全都中了箭。'
vs 09 0 1 Sub '可中箭的人……\N一個都沒死。'
vs 10 0 0 Sub '天族主帥子淵想知道，\N射箭的人到底是誰。'
vs 10 1 3 Sub '所以……\N他走進了迷霧林。'
vs 11 0 1 Sub '他還不知道——\N那個人，'
vs 11 2 2 Girl '是個姑娘。'
# 字幕之间不重叠；间隔不到半秒就直接接上，免得闪
awk -F'\t' '
  function ts(x,  h,m,s){h=int(x/3600); m=int((x-h*3600)/60); s=x-h*3600-m*60; return sprintf("%d:%02d:%05.2f",h,m,s)}
  {st[NR]=$1; en[NR]=$2; sy[NR]=$3; tx[NR]=$4}
  END{for(i=1;i<=NR;i++){e=en[i]; if(i<NR && st[i+1]-e<0.5) e=st[i+1]
      printf "Dialogue: 0,%s,%s,%s,,0,0,0,,%s\n", ts(st[i]), ts(e), sy[i], tx[i]}}' "$B/subs.tsv" >> "$B/subs.ass"
# 片尾字卡：三行一直停到最后
endcard() { printf 'Dialogue: 0,%s,%s,%s,,0,0,0,,%s\n' "$(ts $1)" "$(ts $TOTAL)" "$2" "$3" >> "$B/subs.ass"; }
endcard "$(f "${P[12.0]} - 0.10")" Sub   '一見阿奴，誤終生。'
endcard "$(f "${P[12.1]} - 0.10")" Title '{\fad(300,0)\pos(540,860)}《迷霧春秋》'
endcard "$(f "${E[12.1]} + 0.30")" Small '{\fad(300,0)\pos(540,1010)}全書完結・免費閱讀・連結在主頁'

# ---------- 画面 ----------
FPS=30; vin=(); vf=""; k=0
for row in "${SHOTS[@]}"; do
  set -- $row; n=$1; zs=$2; ze=$3; cx=$4; cy=$5
  N=$(awk -v d="${D[$n]}" -v r=$FPS 'BEGIN{printf "%d", d*r+0.5}')
  vin+=(-i "$(img $n)")
  extra=""
  case $n in
    01|09|11) extra=",fade=t=out:st=$(f "${D[$n]} - 0.3"):d=0.3" ;;
    02|10|12) extra=",fade=t=in:d=0.3" ;;
  esac
  vf+="[$k:v]scale=2160:3840:force_original_aspect_ratio=increase,crop=2160:3840,"
  vf+="zoompan=z='$zs+($ze-$zs)*on/$((N-1))':x='(iw-iw/zoom)*$cx':y='(ih-ih/zoom)*$cy':d=$N:s=1080x1920:fps=$FPS$extra,setsar=1[v$n];"
  k=$((k+1))
done
cat_in=""; for row in "${SHOTS[@]}"; do set -- $row; cat_in+="[v$1]"; done
vf+="${cat_in}concat=n=${#SHOTS[@]}:v=1:a=0,format=yuv420p,subtitles=subs.ass:fontsdir=fonts[vout];"

# ---------- 声音 ----------
ain=(); af=""; mix=""; j=$k; m=0
ms() { awk -v x="$1" 'BEGIN{printf "%d", (x<0?0:x)*1000}'; }
add() { # 文件 处理链 成片里的开始时间
  ain+=(-i "$1"); af+="[$j:a]$2,aresample=48000,adelay=$(ms $3):all=1[a$m];"; mix+="[a$m]"; j=$((j+1)); m=$((m+1)); }
sfx() { ls "$V"/*"$1"* 2>/dev/null | grep -v -e 迷霧春秋_ | head -1 || true; }
opt() { [ -n "$1" ] && add "$@" || true; }   # 素材不存在就跳过

# 旁白：一条录音按段截出来，加速后放到对应位置
ain+=(-i "$WAV"); NC=${#CLIPS[@]}; af+="[$j:a]asplit=$NC$(for c in $(seq 0 $((NC-1))); do printf '[w%d]' $c; done);"; j=$((j+1)); c=0
for clip in "${CLIPS[@]}"; do set -- $clip
  a=$(awk -v x="$1" 'BEGIN{x-=0.05; printf "%.3f", x<0?0:x}'); b=$(f "$2 + 0.12")
  af+="[w$c]atrim=$a:$b,asetpts=PTS-STARTPTS,atempo=$TEMPO,afade=t=in:d=0.03,afade=t=out:st=$(f "($b - $a) / $TEMPO - 0.05"):d=0.05,aresample=48000,adelay=$(ms "$(f "$3 - ($1 - $a) / $TEMPO")"):all=1[a$m];"
  mix+="[a$m]"; m=$((m+1)); c=$((c+1)); done

END01=$(f "${S[01]} + ${D[01]} - 0.6")      # 01「走了进去」说完，静音半秒
WIND=$(sfx howling-wind); DRONE=$(sfx drone)
opt "$WIND"  "atrim=3:$(f "3 + $END01"),asetpts=PTS-STARTPTS,volume=0.55,afade=t=out:st=$(f "$END01 - 0.4"):d=0.4" 0
opt "$DRONE" "volume=0.5,afade=t=out:st=6.2:d=0.6" "$(f "$END01 - 6.8")"      # 嗡鸣越来越响，在「走了进去」收住
opt "$WIND"  "atrim=8:$(f "8 + ${D[10]}"),asetpts=PTS-STARTPTS,volume=0.45,afade=t=in:d=0.6,afade=t=out:st=$(f "${D[10]} - 0.5"):d=0.5" "${S[10]}"
opt "$DRONE" "volume=0.35,afade=t=in:d=0.5,afade=t=out:st=6.2:d=0.6" "$(f "${S[10]} + ${D[10]} - 6.8")"

# 琵琶配乐：02 进；从 06 结尾开始慢慢淡出，在 07 的拉弓声底下渐渐消失，08 箭雨前收完
BGM=$(sfx bamboo-grove)
if [ -n "$BGM" ]; then L=$(f "${S[08]} - ${S[02]}"); FO=$(f "${S[07]} - 0.6 - ${S[02]}")
  opt "$BGM" "atrim=0:$L,asetpts=PTS-STARTPTS,volume=0.22,afade=t=in:d=0.3,afade=t=out:st=$FO:d=$(f "$L - $FO"):curve=qsin" "${S[02]}"; fi
opt "$(sfx war-drum)"  "atrim=0:${D[05]},asetpts=PTS-STARTPTS,volume=0.65,afade=t=out:st=$(f "${D[05]} - 0.4"):d=0.4" "${S[05]}"
opt "$(sfx bow-sound)" "atrim=0:2.2,asetpts=PTS-STARTPTS,volume=1.4,afade=t=out:st=1.8:d=0.4" "${S[07]}"
ARROW=$(sfx arrow-swish)                    # 08：一声「嗖」，再叠成满屏箭雨
if [ -n "$ARROW" ]; then
  for x in "-0.25 1.0" "0.20 0.6" "0.35 0.5" "0.55 0.7" "0.80 0.45" "1.05 0.6" "1.40 0.5" "1.75 0.55" "2.20 0.45" "2.70 0.4"; do
    set -- $x; add "$ARROW" "volume=$2" "$(f "${S[08]} + ($1)")"; done; fi
STING=$(sfx stinger)                        # 11「是个姑娘」之后转温柔
if [ -n "$STING" ]; then G=$(f "${E[11.2]} + 0.15"); L=$(f "$TOTAL - $G")
  add "$STING" "atrim=0:$L,asetpts=PTS-STARTPTS,volume=0.6,afade=t=out:st=$(f "$L - 1.5"):d=1.5" "$G"; fi
echo "混进去的音轨：$m 轨（含旁白 $NC 段）"
af+="${mix}amix=inputs=$m:normalize=0:duration=longest,apad,atrim=0:$TOTAL,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[aout]"

# ---------- 合成 ----------
cd "$B"
echo "正在合成视频（大约需要几分钟）……"
ffmpeg -hide_banner -loglevel error -stats -y "${vin[@]}" "${ain[@]}" \
  -filter_complex "$vf$af" -map "[vout]" -map "[aout]" \
  -c:v libx264 -preset slow -crf 18 -profile:v high -pix_fmt yuv420p -r $FPS \
  -c:a aac -b:a 192k -ar 48000 -movflags +faststart -t "$TOTAL" out.mp4
mv out.mp4 "$OUT"

# 封面：镜头 01 + 大字，放在画面中间（Instagram 主页网格只显示中间 3:4）
cat > cover.ass <<'EOF'
[Script Info]
PlayResX: 1080
PlayResY: 1920
ScaledBorderAndShadow: yes
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Big,Microsoft JhengHei,124,&H00FFFFFF,&H00FFFFFF,&H00101010,&H96000000,1,0,0,0,100,100,6,0,1,9,4,5,60,60,0,1
Style: Small,Microsoft JhengHei,66,&H0060D8F0,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,8,0,1,5,2,5,60,60,0,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:00.00,0:00:01.00,Big,,0,0,0,,{\pos(540,820)}凡人進去必死
Dialogue: 0,0:00:00.00,0:00:01.00,Small,,0,0,0,,{\pos(540,990)}他卻走了進去｜迷霧春秋
EOF
ffmpeg -hide_banner -loglevel error -y -i "$(img 01)" \
  -vf "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,subtitles=cover.ass:fontsdir=fonts" \
  -frames:v 1 -q:v 2 "$V/迷霧春秋_封面.jpg"

echo "完成：$OUT"
echo "      $V/迷霧春秋_封面.jpg"
