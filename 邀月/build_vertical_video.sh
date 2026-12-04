#!/usr/bin/env bash
# 《邀月》竖版宣传视频（YouTube Shorts／Instagram Reels）一键合成。
# 按「竖版短视频脚本.md」剪辑：图片推拉 + 旁白 + 字幕 +（可选）音效和配乐。
#
# 素材放在 邀月/videos/：01–10.jpeg、01-10.wav（全部旁白），以及重录的 02.wav、04.wav、10.wav。
# 音效和配乐是可选的——文件名里含下面的关键字就会自动混进去，没有就跳过：
#   bgm       背景音乐（古琴／笛子）。镜头 07 少年说话时会自动停掉，08 再回来
#   wind      风声（镜头 01）          crow      乌鸦叫（镜头 01）
#   drum      战鼓（镜头 02）          carriage  马车声（镜头 03）
#   gallop    马蹄声（镜头 06）        guqin     古琴一声（结尾）
# 运行（Git Bash）：  bash 邀月/build_vertical_video.sh
# 输出：邀月/videos/邀月_竖版宣传.mp4（1080×1920，30fps）、邀月/videos/邀月_封面.jpg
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
OUT="$V/邀月_竖版宣传.mp4"
f() { awk "BEGIN{printf \"%.3f\", $*}"; }

# ---------- 镜头表 ----------
# 编号 | 旁白文件 | 旁白在文件里的起止(秒) | 开口前留白 | 说完后留白 | 推拉：起始缩放 结束缩放 中心x 中心y
# 02、04、10 用单独重录的 02.wav／04.wav／10.wav，其余从 01-10.wav 里截。换了录音要改这里的起止时间。
SHOTS=(
"01 01-10 0.00  3.08  0.15 0.50  1.00 1.15 .40 .30"
"02 02    0.00  5.46  0.30 0.50  1.15 1.00 .50 .50"
"03 01-10 11.16 14.06 0.30 0.70  1.00 1.20 .50 .40"
"04 04    0.00  2.36  0.50 0.70  1.00 1.15 .55 .55"
"05 01-10 15.27 22.57 0.50 0.60  1.20 1.32 .50 .65"
"06 01-10 23.56 27.30 0.30 0.50  1.00 1.15 .45 .70"
"07 01-10 28.21 32.10 0.80 0.90  1.00 1.12 .50 .65"
"08 01-10 33.09 37.11 0.40 0.50  1.00 1.10 .50 .45"
"09 01-10 38.12 43.61 0.30 0.70  1.00 1.12 .50 .60"
"10 10    0.00  5.41  0.40 2.30  1.08 1.00 .50 .50"
)
declare -A S D A L W
t=0
for row in "${SHOTS[@]}"; do
  set -- $row; n=$1
  [ -f "$V/$n.jpeg" ] || { echo "缺少 videos/$n.jpeg"; exit 1; }
  [ -f "$V/$2.wav" ]  || { echo "缺少 videos/$2.wav"; exit 1; }
  d=$(f "$5 + $4 - $3 + $6"); W[$n]="$V/$2.wav"; A[$n]=$3; L[$n]=$5
  S[$n]=$t; D[$n]=$d; t=$(f "$t + $d")
done
TOTAL=$t
echo "总长：${TOTAL} 秒"

# ---------- 字幕（ASS） ----------
ts() { awk -v x="$1" 'BEGIN{h=int(x/3600); m=int((x-h*3600)/60); s=x-h*3600-m*60; printf "%d:%02d:%05.2f", h, m, s}'; }
w2t() { f "${S[$1]} + ${L[$1]} + $2 - ${A[$1]}"; }        # 录音里的时间 → 成片时间
abs() { printf 'Dialogue: %s,%s,%s,%s,,0,0,0,,%s\n' "$1" "$(ts $2)" "$(ts $3)" "$4" "$5" >> "$B/subs.ass"; }
vs()  { abs 0 "$(w2t $1 $2)" "$(f "$(w2t $1 $3) + 0.25")" "$4" "$5"; }  # 旁白字幕：按录音里的停顿切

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
Style: Girl,Microsoft JhengHei,64,&H00D2E6FF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,5,2,8,80,80,500,1
Style: Boy,Microsoft JhengHei,64,&H0080DCF5,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,5,2,8,80,80,500,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
EOF
# 只保留旁白字幕（原来的「大字幕」和旁白重复，已拿掉）。字幕放在画面上方 26% 左右，避开平台界面。
vs 01 0.00 3.08  Sub  '十二歲那年，\N她在樹上躲了一整夜。'
vs 02 0.00 1.02  Sub  '長安兵變。'
vs 02 1.59 5.46  Sub  '天亮的時候，偌大的將軍府，\N只剩下她一個人。'
vs 03 11.16 14.06 Sub '連訂了親的人家，\N都坐上馬車走了。'
vs 04 0.00 2.36  Sub  '她手裡，\N只剩下一枚石印。'
vs 05 15.27 18.98 Sub '那是兩年前，一個病弱的少年\N交給她的秘密。'
vs 05 19.99 22.57 Girl '「你幫我保守秘密，\N我也幫你保守秘密。」'
vs 06 23.56 27.30 Sub '千里之外，那個少年\N收到消息，連夜上馬。'
vs 07 28.21 32.10 Boy '「把邀月山莊當作自己的家，\N把我們當作家人，好不好？」'
vs 08 33.09 37.11 Sub '邀月山莊，第一次\N為一個外人，打開了大門。'
vs 09 38.12 40.50 Sub '一座山莊，兩段半愛情……'
vs 09 41.39 43.61 Sub '還有一份，說不出口的心意。'
vs 10 0.00 3.59  Sub  '《邀月》，\N全書完結，免費閱讀。'
abs 0 "$(w2t 10 4.14)" "$TOTAL" Sub '{\fad(200,0)}連結在主頁。'   # 最后一句停到片尾

# ---------- 画面 ----------
FPS=30; vin=(); vf=""; k=0
for row in "${SHOTS[@]}"; do
  set -- $row; n=$1; shift 6; zs=$1; ze=$2; cx=$3; cy=$4
  N=$(awk -v d="${D[$n]}" -v r=$FPS 'BEGIN{printf "%d", d*r+0.5}')
  vin+=(-i "$V/$n.jpeg")
  extra=""
  case $n in
    03|07|09) extra=",fade=t=out:st=$(f "${D[$n]} - 0.4"):d=0.4" ;;
    04)       extra=",fade=t=in:d=0.4,fade=t=out:st=$(f "${D[$n]} - 0.4"):d=0.4" ;;
    05|08|10) extra=",fade=t=in:d=0.4" ;;
  esac
  vf+="[$k:v]scale=2160:3840:force_original_aspect_ratio=increase,crop=2160:3840,"
  vf+="zoompan=z='$zs+($ze-$zs)*on/$((N-1))':x='(iw-iw/zoom)*$cx':y='(ih-ih/zoom)*$cy':d=$N:s=1080x1920:fps=$FPS$extra,setsar=1[v$n];"
  k=$((k+1))
done
cat_in=""; for row in "${SHOTS[@]}"; do set -- $row; cat_in+="[v$1]"; done
vf+="${cat_in}concat=n=${#SHOTS[@]}:v=1:a=0,format=yuv420p,subtitles=subs.ass:fontsdir=fonts[vout];"

# ---------- 声音 ----------
ain=(); af=""; mix=""; j=$k; m=0
add() { # 文件 处理链 成片里的开始时间
  ain+=(-i "$1"); af+="[$j:a]$2,aresample=48000,adelay=$(awk -v x="$3" 'BEGIN{printf "%d", x*1000}'):all=1[a$m];"; mix+="[a$m]"; j=$((j+1)); m=$((m+1)); }
sfx() { ls "$V"/*"$1"* 2>/dev/null | grep -v -e 邀月_ | head -1 || true; }
opt() { [ -n "$1" ] && add "$@" || true; }   # 素材不存在就跳过

for row in "${SHOTS[@]}"; do set -- $row
  a=$(awk -v x="$3" 'BEGIN{x-=0.05; printf "%.3f", x<0?0:x}'); b=$(f "$4 + 0.10")
  add "${W[$1]}" "atrim=$a:$b,asetpts=PTS-STARTPTS,afade=t=in:d=0.04,volume=1.0" "$(f "${S[$1]} + $5 - ($3 - $a)")"; done

opt "$(sfx wind)"     "atrim=0:${D[01]},asetpts=PTS-STARTPTS,volume=0.5,afade=t=out:st=$(f "${D[01]} - 0.5"):d=0.5" 0
opt "$(sfx crow)"     "atrim=0:3,asetpts=PTS-STARTPTS,volume=0.35" 0.8
opt "$(sfx drum)"     "atrim=0:2.5,asetpts=PTS-STARTPTS,volume=0.7,afade=t=out:st=2.1:d=0.4" "${S[02]}"
opt "$(sfx carriage)" "atrim=0:${D[03]},asetpts=PTS-STARTPTS,volume=0.5,afade=t=out:st=$(f "${D[03]} - 1.5"):d=1.5" "${S[03]}"
opt "$(sfx gallop)"   "atrim=0:${D[06]},asetpts=PTS-STARTPTS,volume=0.4,afade=t=in:d=0.5,afade=t=out:st=$(f "${D[06]} - 0.8"):d=0.8" "${S[06]}"
opt "$(sfx guqin)"    "atrim=0:4,asetpts=PTS-STARTPTS,volume=0.7,afade=t=out:st=3:d=1" "$(f "${S[10]} + ${D[10]} - 2.4")"
BGM=$(sfx bgm)
if [ -n "$BGM" ]; then
  P1=$(f "${S[07]} + 0.6")                      # 07 少年开口前音乐停
  P2=$(f "$TOTAL - ${S[08]}")
  add "$BGM" "atrim=0:$P1,asetpts=PTS-STARTPTS,volume=0.16,afade=t=in:d=1,afade=t=out:st=$(f "$P1 - 0.8"):d=0.8" 0
  add "$BGM" "atrim=$P1:$(f "$P1 + $P2"),asetpts=PTS-STARTPTS,volume=0.18,afade=t=in:d=1.2,afade=t=out:st=$(f "$P2 - 1.5"):d=1.5" "${S[08]}"
fi
echo "混进去的音效：$m 轨（含旁白 10 轨）"
af+="${mix}amix=inputs=$m:normalize=0:duration=longest,apad,atrim=0:$TOTAL,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[aout]"

# ---------- 合成 ----------
cd "$B"
echo "正在合成视频（大约需要几分钟）……"
ffmpeg -hide_banner -loglevel error -stats -y "${vin[@]}" "${ain[@]}" \
  -filter_complex "$vf$af" -map "[vout]" -map "[aout]" \
  -c:v libx264 -preset slow -crf 18 -profile:v high -pix_fmt yuv420p -r $FPS \
  -c:a aac -b:a 192k -ar 48000 -movflags +faststart -t "$TOTAL" out.mp4
mv out.mp4 "$OUT"

# 封面：镜头 07 + 大字，放在画面中间（Instagram 主页网格只显示中间 3:4）
cat > cover.ass <<'EOF'
[Script Info]
PlayResX: 1080
PlayResY: 1920
ScaledBorderAndShadow: yes
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Big,Microsoft JhengHei,108,&H00FFFFFF,&H00FFFFFF,&H00101010,&H96000000,1,0,0,0,100,100,6,0,1,8,4,5,60,60,0,1
Style: Small,Microsoft JhengHei,72,&H0060D8F0,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,16,0,1,5,2,5,60,60,0,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:00.00,0:00:01.00,Big,,0,0,0,,{\pos(540,640)}把這裡\N當作你的家
Dialogue: 0,0:00:00.00,0:00:01.00,Small,,0,0,0,,{\pos(540,1560)}《邀月》
EOF
ffmpeg -hide_banner -loglevel error -y -i "$V/07.jpeg" \
  -vf "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,subtitles=cover.ass:fontsdir=fonts" \
  -frames:v 1 -q:v 2 "$V/邀月_封面.jpg"

echo "完成：$OUT"
echo "      $V/邀月_封面.jpg"
