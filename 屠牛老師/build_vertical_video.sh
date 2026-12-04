#!/usr/bin/env bash
# 《屠牛老师》竖版宣传视频（YouTube Shorts／Instagram Reels）一键合成。
# 按「竖版短视频脚本.md」剪辑：图片推拉 + 旁白 + 音效 + 背景音乐 + 烧录字幕。
#
# 素材都放在 屠牛老師/videos/（01–13.jpg、01–13.wav、15.wav（cover.jpg 在上一层）、音效 mp3、Kevin MacLeod - Ghost Story.mp3）。
# 运行（Git Bash）：  bash 屠牛老師/build_vertical_video.sh
# 输出：屠牛老師/videos/屠牛老师_竖版宣传.mp4（1080×1920，30fps，两个平台通用）
#                      屠牛老師/videos/屠牛老师_封面.jpg（Instagram 封面）
# 换了某条旁白或某张图，直接重新运行即可，镜头时长会按旁白长度自动调整。
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
V="$HERE/videos"
if ! command -v ffmpeg >/dev/null; then
  FF=$(ls -d "$LOCALAPPDATA"/Microsoft/WinGet/Packages/Gyan.FFmpeg*/*/bin 2>/dev/null | head -1 || true)
  [ -n "$FF" ] && export PATH="$(cygpath -u "$FF" 2>/dev/null || echo "$FF"):$PATH"
fi
command -v ffmpeg >/dev/null || { echo "找不到 ffmpeg，请先安装：winget install Gyan.FFmpeg"; exit 1; }

B="$(mktemp -d)"; trap 'rm -rf "$B"' EXIT
mkdir -p "$B/fonts"; cp /c/Windows/Fonts/msjhbd.ttc "$B/fonts/"   # 只放微軟正黑體粗體，否則字幕會用到細體
OUT="$V/屠牛老师_竖版宣传.mp4"

dur() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }
f() { awk "BEGIN{printf \"%.3f\", $*}"; }

# ---------- 镜头表 ----------
# 编号 | 旁白开始(秒，相对镜头) | 旁白结束后留白(秒) | 推拉：起始缩放 结束缩放 中心x 中心y（0–1）
# 旁白开始写「-」的是全黑镜头，第三个数是时长。04k：电话挂断后的黑场过渡（忙音）。
# 第二版：01 梦里打开盒子（新图）、02 书房背影（原 03.jpg）、03 电话（原 01.jpg）、
#         04 铜盒＋沙哑声（原 02.jpg＋原 01.wav）、05 小孩房间。第一版素材备份在 videos/第一版素材/。
SHOTS=(
"01 0.4 0.6 1.00 1.22 .48 .64"
"02 0.2 0.6 1.00 1.10 .50 .40"
"03 0.2 1.3 1.20 1.45 .42 .55"
"04 0.2 1.1 1.00 1.15 .50 .60"
"04k - 0.6"
"05 0.4 0.5 1.00 1.12 .45 .45"
"06 0.8 0.6 1.05 1.15 .50 .45"
"07 0.2 0.5 1.00 1.10 .50 .80"
"08 0.3 0.7 1.00 1.08 .30 .40"
"09 0.3 0.4 1.00 1.15 .50 .70"
"10 0.3 0.6 1.00 1.30 .50 .88"
"11 0.3 0.7 1.00 1.18 .50 .55"
"12 0.5 0.7 1.15 1.00 .50 .50"
"13 0.4 1.5 1.00 1.12 .50 .60"
"14 - 4.0"
"15 0.6 0.7 1.00 1.04 .50 .30"
"16 - 1.0"
)
missing=""
for row in "${SHOTS[@]}"; do set -- $row; [ "$2" = "-" ] && continue
  [ -f "$V/$1.wav" ] || missing+=" $1.wav"; [ "$1" = 15 ] || [ -f "$V/$1.jpg" ] || missing+=" $1.jpg"; done
[ -z "$missing" ] || { echo "videos/ 里还缺这些素材：$missing"; exit 1; }

declare -A S D VO TL
t=0
for row in "${SHOTS[@]}"; do
  set -- $row; n=$1
  if [ "$2" = "-" ]; then d=$3; else
    # 旁白文件末尾的静音不算，取最后一段声音结束的位置
    w="$V/$n.wav"; len=$(dur "$w")
    tail=$(ffmpeg -hide_banner -i "$w" -af silencedetect=n=-38dB:d=0.15 -f null - 2>&1 \
           | awk -v L="$len" '/silence_start/{s=$NF} /silence_end/{e=$5} END{ if (s!="" && (e=="" || e+0>=L-0.02)) print s; else print L }')
    d=$(f "$2 + $tail + $3"); VO[$n]=$2; TL[$n]=$tail
  fi
  S[$n]=$t; D[$n]=$d; t=$(f "$t + $d")
done
TOTAL=$t
echo "总长：${TOTAL} 秒"

# ---------- 字幕（ASS） ----------
sub() { # 镜头 起(相对旁白) 止(相对旁白) 样式 文字
  local a b; a=$(f "${S[$1]} + ${VO[$1]} + $2"); b=$(f "${S[$1]} + ${VO[$1]} + $3")
  printf 'Dialogue: 0,%s,%s,%s,,0,0,0,,%s\n' "$(ts $a)" "$(ts $b)" "$4" "$5" >> "$B/subs.ass"; }
ts() { awk -v x="$1" 'BEGIN{h=int(x/3600); m=int((x-h*3600)/60); s=x-h*3600-m*60; printf "%d:%02d:%05.2f", h, m, s}'; }
say() { sub "$1" 0 "$(f "${TL[$1]} + 0.3")" "$2" "$3"; }   # 整句字幕：从开口到说完（新录的旁白用这个，不用手调时间）
abs() { printf 'Dialogue: 1,%s,%s,%s,,0,0,0,,%s\n' "$(ts $1)" "$(ts $2)" "$3" "$4" >> "$B/subs.ass"; }

cat > "$B/subs.ass" <<'EOF'
[Script Info]
ScriptType: v4.00+
PlayResX: 1080
PlayResY: 1920
WrapStyle: 2
ScaledBorderAndShadow: yes

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Sub,Microsoft JhengHei,62,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,4,2,2,90,150,600,1
Style: Rasp,Microsoft JhengHei,62,&H00C8E1CD,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,4,0,1,4,2,2,90,150,600,1
Style: Hook,Microsoft JhengHei,80,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,4,0,1,6,3,8,90,150,300,1
Style: Card,Microsoft JhengHei,50,&H00D8D8D8,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,6,0,1,0,0,5,90,90,0,1
Style: Title1,Microsoft JhengHei,66,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,6,0,1,4,2,8,60,60,0,1
Style: Title2,Microsoft JhengHei,52,&H0060D8F0,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,4,0,1,4,2,8,60,60,0,1
Style: Title3,Microsoft JhengHei,34,&H00C0C0C0,&H00FFFFFF,&H00000000,&H96000000,0,0,0,0,100,100,2,0,1,3,1,8,60,60,0,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
EOF
abs 0 "$(f "${S[03]}")" Hook '{\fad(0,300)}我寫的恐怖小說，\N{\c&H3C3CE6&}開始變成真的了'
say 01 Sub  '我在夢裡，\N打開了一個盒子。'
say 02 Sub  '從那天起，\N有些東西就不對了。'
say 03 Sub  '先是在辦公室，\N接到了一個莫名其妙的電話——'
sub 04 0 2.6 Rasp '那個盒子……不能開！'
say 05 Sub  '接著，我在自己家裡，\N看到了那個夢裡的盒子。'
sub 06 0 1.7 Sub  '夢裡的東西……'
sub 07 -0.2 3.7 Sub '……開始一樣一樣，\N變成了真的。'
sub 08 0 3.9 Sub  '連睡在身邊的人，\N都變得陌生。'
sub 09 0 3.7 Sub  '我開始追查，\N這些夢到底從哪裡來。'
sub 09 3.7 7.8 Sub '可是，查得越深……\N就越可怕。'
sub 10 0 3.3 Sub  '我好像一直在往下墜。'
sub 10 3.3 8.6 Sub '而深淵裡，有一雙眼睛……\N一直盯著我。'
sub 11 0 3.1 Sub  '答案，就在那扇門後面。'
sub 12 0 4.2 Rasp '你生下來，\N就是做牛馬的命。'
sub 13 0 4.4 Sub  '可是……你確定，\N你現在是醒著的嗎？'
abs "$(f "${S[14]} + 0.3")" "$(f "${S[14]} + ${D[14]} - 0.1")" Card '{\fad(900,600)}由真實事件改編\N\N獻給所有在格子間裡消耗生命的人'
T15a=$(f "${S[15]} + 0.3"); T15b=$(f "${S[15]} + ${D[15]}")
abs $T15a $T15b Title1 '{\fad(500,0)\pos(540,1225)}全書完結｜免費閱讀'
abs $T15a $T15b Title2 '{\fad(500,0)\pos(540,1315)}▶ 連結在主頁'
abs $T15a $T15b Title3 '{\fad(500,0)\pos(540,1395)}中文｜English｜日本語｜한국어｜Español'

# ---------- 画面 ----------
FPS=30; vin=(); vf=""; k=0
for row in "${SHOTS[@]}"; do
  set -- $row; n=$1; N=$(awk -v d="${D[$n]}" -v r=$FPS 'BEGIN{printf "%d", d*r+0.5}')
  if [ "$2" = "-" ]; then
    vin+=(-f lavfi -t "${D[$n]}" -i "color=c=black:s=1080x1920:r=$FPS"); vf+="[$k:v]setsar=1[v$n];"; k=$((k+1)); continue
  fi
  case $n in
    15) vin+=(-i "$HERE/cover.jpg"); src="[$k:v]split[c1][c2];[c1]scale=-2:1920,crop=1080:1920,boxblur=30:3,eq=brightness=-0.28[bg];[c2]scale=720:-2[fg];[bg][fg]overlay=(W-w)/2:200,scale=2160:3840" ;;
    *)  vin+=(-i "$V/$n.jpg"); src="[$k:v]scale=2160:3840:force_original_aspect_ratio=increase,crop=2160:3840" ;;
  esac
  zs=$4; ze=$5; cx=$6; cy=$7
  z="$zs+($ze-$zs)*on/$((N-1))"
  if [ "$cy" = pan ]; then y="(ih-ih/zoom)*(1-on/$((N-1)))"; else y="(ih-ih/zoom)*$cy"; fi
  extra=""
  [ $n = 06 ] && extra=",crop=1040:1846:'20+18*sin(n*2.1)*max(0,1-n/15)':'37+30*cos(n*2.7)*max(0,1-n/15)',scale=1080:1920"
  [ $n = 01 ] && extra=",fade=t=out:st=$(f "${D[01]} - 0.5"):d=0.5"
  [ $n = 02 ] && extra=",fade=t=in:st=0:d=0.5"
  [ $n = 04 ] && extra=",fade=t=out:st=$(f "${D[04]} - 0.9"):d=0.9"
  [ $n = 05 ] && extra=",fade=t=in:st=0:d=0.6"
  [ $n = 13 ] && extra=",fade=t=out:st=$(f "${D[13]} - 1.3"):d=1.2"
  [ $n = 15 ] && extra=",fade=t=in:st=0:d=0.6"
  vf+="$src,zoompan=z='$z':x='(iw-iw/zoom)*$cx':y='$y':d=$N:s=1080x1920:fps=$FPS$extra,setsar=1[v$n];"
  k=$((k+1))
done
cat_in=""; for row in "${SHOTS[@]}"; do set -- $row; cat_in+="[v$1]"; done
vf+="${cat_in}concat=n=${#SHOTS[@]}:v=1:a=0,format=yuv420p,subtitles=subs.ass:fontsdir=fonts[vout];"

# ---------- 声音 ----------
ain=(); af=""; mix=""; j=$k; m=0
add() { # 文件 混音标签处理链 绝对开始时间
  ain+=(-i "$1"); af+="[$j:a]$2,adelay=$(awk -v x="$3" 'BEGIN{printf "%d", x*1000}'):all=1[a$m];"; mix+="[a$m]"; j=$((j+1)); m=$((m+1)); }
addl() { ain+=(-stream_loop 3); add "$@"; }
sfx() { ls "$V"/*"$1"* | head -1; }

for row in "${SHOTS[@]}"; do set -- $row; [ "$2" = "-" ] && continue
  add "$V/$1.wav" "aresample=48000,volume=1.0" "$(f "${S[$1]} + ${VO[$1]}")"; done
RING=$(sfx telephone-ringing); HEART=$(sfx heartbeat); PIANO=$(sfx piano); WIND=$(sfx desert-wind)
# 01：梦里开盒子，低语从第一帧开始；切到 02 时「呼」一声
add  "$(sfx strange-whispers)" "atrim=0:${D[01]},asetpts=PTS-STARTPTS,volume=1.1,afade=t=out:st=$(f "${D[01]} - 0.6"):d=0.6" 0
add  "$(sfx simple-whoosh)" "atrim=0.27:2.0,asetpts=PTS-STARTPTS,volume=0.35" "$(f "${S[02]} - 0.35")"
# 03：「……莫名其妙的电话——」说完，电话铃响一声被接起
add  "$RING"  "atrim=0.3:1.35,asetpts=PTS-STARTPTS,afade=t=out:st=0.95:d=0.1" "$(f "${S[03]} + ${VO[03]} + ${TL[03]} + 0.15")"
# 04→05 过渡：电话被挂断，忙音「嘟、嘟、嘟」（合成：480+620Hz，响 0.35 秒停 0.35 秒，过电话频段），画面同时暗下去
ain+=(-f lavfi)
add  "aevalsrc='if(lt(mod(t,0.7),0.35),0.25*(sin(2*PI*480*t)+sin(2*PI*620*t)),0)':s=48000:d=1.75" "highpass=f=300,lowpass=f=3400,afade=t=out:st=1.4:d=0.35" "$(f "${S[04]} + ${D[04]} - 0.9")"
add  "$(sfx bug-crawl)" "atrim=0:2.6,asetpts=PTS-STARTPTS,volume=2.5,afade=t=in:d=0.3,afade=t=out:st=2.2:d=0.4" "${S[04]}"
# 05：玻璃碎卡在句末「盒子」
add  "$(sfx glass-breaking)" "atrim=0:2,asetpts=PTS-STARTPTS,volume=0.7" "$(f "${S[05]} + ${VO[05]} + ${TL[05]} - 0.4")"
add  "$(sfx horror-impact)" "atrim=0:3.2,asetpts=PTS-STARTPTS,volume=0.6" "${S[06]}"
add  "$(sfx woman-scream)" "atrim=0.15:1.1,asetpts=PTS-STARTPTS,volume=0.8" "$(f "${S[06]} + 0.05")"
add  "$(sfx walking-in-tunnel)" "atrim=0:2.8,asetpts=PTS-STARTPTS,volume=0.8,afade=t=out:st=2.75:d=0.05,apad=pad_dur=1.2,aecho=0.8:0.6:280|560:0.35|0.2" "${S[07]}"
add  "$(sfx clock-ticking)" "atrim=0:${D[08]},asetpts=PTS-STARTPTS,volume=1.5,afade=t=in:d=0.3,afade=t=out:st=$(f "${D[08]} - 0.5"):d=0.5" "${S[08]}"
add  "$(sfx strange-whispers)" "atrim=0:$(f "${D[08]} - 0.3"),asetpts=PTS-STARTPTS,volume=1.3,afade=t=in:d=1,afade=t=out:st=$(f "${D[08]} - 1.3"):d=1" "$(f "${S[08]} + 0.3")"
add  "$(sfx writing-with-pencil)" "atrim=1:$(f "1 + ${D[09]}"),asetpts=PTS-STARTPTS,volume=0.7,afade=t=in:d=0.3,afade=t=out:st=$(f "${D[09]} - 0.6"):d=0.6" "${S[09]}"
HB_END=$(f "${D[10]} - 0.6")   # 「盯着我」说完，心跳戛然而止
addl "$HEART" "atrim=0:$(f "${D[09]} - 1.2"),asetpts=PTS-STARTPTS,volume=0.15,afade=t=in:d=1" "$(f "${S[09]} + 1.2")"
addl "$HEART" "atrim=7:24,asetpts=PTS-STARTPTS,atempo=1.4,atrim=0:$HB_END,volume=0.22,afade=t=out:st=$(f "$HB_END - 0.05"):d=0.05" "${S[10]}"
add  "$(sfx simple-whoosh)" "atrim=0.27:2.7,asetpts=PTS-STARTPTS,volume=0.5" "$(f "${S[10]} + 0.1")"
add  "$WIND"  "atrim=12:$(f "12 + ${D[10]}"),asetpts=PTS-STARTPTS,volume=0.5,afade=t=in:d=0.5,afade=t=out:st=$(f "$HB_END - 0.3"):d=0.3" "${S[10]}"
add  "$(sfx old-door)" "atrim=0:${D[11]},asetpts=PTS-STARTPTS,volume=1.5,afade=t=out:st=$(f "${D[11]} - 0.3"):d=0.3" "${S[11]}"
PIANO_LEN=$(f "${D[12]} + ${D[13]} + ${D[14]} - 0.2"); [ "$(awk "BEGIN{print ($PIANO_LEN > 12.85)}")" = 1 ] && PIANO_LEN=12.85
add  "$PIANO" "atrim=0:$PIANO_LEN,asetpts=PTS-STARTPTS,volume=0.35,afade=t=out:st=$(f "$PIANO_LEN - 1.3"):d=1.25" "${S[12]}"
MUS="$V/Kevin MacLeod - Ghost Story.mp3"
add  "$MUS"   "atrim=0:${S[12]},asetpts=PTS-STARTPTS,volume=0.18,afade=t=out:st=$(f "${S[12]} - 0.8"):d=0.8" 0
add  "$MUS"   "atrim=40:$(f "40 + ${D[15]}"),asetpts=PTS-STARTPTS,volume=0.28,afade=t=in:d=1,afade=t=out:st=$(f "${D[15]} - 0.8"):d=0.8" "${S[15]}"
add  "$RING"  "atrim=0.3:1.0,asetpts=PTS-STARTPTS,afade=t=out:st=0.65:d=0.05" "${S[16]}"
af+="${mix}amix=inputs=$m:normalize=0:duration=longest,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,atrim=0:$TOTAL[aout]"

# ---------- 合成 ----------
cd "$B"
echo "正在合成视频（大约需要几分钟）……"
ffmpeg -hide_banner -loglevel error -stats -y "${vin[@]}" "${ain[@]}" \
  -filter_complex "$vf$af" -map "[vout]" -map "[aout]" \
  -c:v libx264 -preset slow -crf 18 -profile:v high -pix_fmt yuv420p -r $FPS \
  -c:a aac -b:a 192k -ar 48000 -movflags +faststart -t "$TOTAL" out.mp4
mv out.mp4 "$OUT"

# Instagram 封面：镜头 04 的铜盒 + 大字（文字放在中间，主页网格裁成 3:4 也看得到）
cat > cover.ass <<'EOF'
[Script Info]
PlayResX: 1080
PlayResY: 1920
ScaledBorderAndShadow: yes
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Big,Microsoft JhengHei,120,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,6,0,1,8,4,5,60,60,0,1
Style: Small,Microsoft JhengHei,64,&H00C8E1CD,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,10,0,1,5,2,5,60,60,0,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:00.00,0:00:01.00,Big,,0,0,0,,{\pos(540,620)}那個盒子，\N{\c&H3C3CE6&}不能開
Dialogue: 0,0:00:00.00,0:00:01.00,Small,,0,0,0,,{\pos(540,1600)}《屠牛老師》
EOF
ffmpeg -hide_banner -loglevel error -y -i "$V/04.jpg" \
  -vf "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,subtitles=cover.ass:fontsdir=fonts" \
  -frames:v 1 -q:v 2 "$V/屠牛老师_封面.jpg"

echo "完成：$OUT"
echo "      $V/屠牛老师_封面.jpg"
