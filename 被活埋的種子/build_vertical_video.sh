#!/usr/bin/env bash
# 《被活埋的种子》竖版短视频「熬药的老太太」（YouTube Shorts／Instagram Reels）一键合成。
# 按「竖版短视频_熬药的老太太.md」剪辑：图片推拉 + 旁白 + 配音字幕 + 音效和配乐。
#
# 素材在 被活埋的種子/videos/熬药的老太太/：
#   00.jpg（横图）01a 01b_new 02–07.jpeg 镜头图（08 是黑屏）
#   01-07.wav               01–07 的全部旁白（一条录音，最后一秒不用）
#   possessed-laugh*.mp3    08 老太太的笑声
#   片尾卡：../../cover.jpg（书封）＋ ../v1/01-26.wav 里「比鬼更可怕的东西是什么？……答案，在最后一章。」
#   音效／配乐按文件名里的关键字找，没有就跳过：
#     music-box 八音盒（01 童谣底下）    stirring-the-pot 搅锅（01、05）   metal-scrape 钢筋刮铁壁（01、05）
#     ambient-horror 恐怖底噪（01–06）   impact-hit 重音（01B「四麻子熬！」）
#     metallic-door 铁门（02）          dog-barking 狗叫（03）             electrical-noise 电流声（04）
#     light-switch 开关声（04 闪灯）    liquid-gurgling 沸腾（05–06）      suspense-riser 渐强（06）
#     haunting-drone 低沉嗡鸣（07）
# 运行（Git Bash）：  bash 被活埋的種子/build_vertical_video.sh
# 输出：videos/熬药的老太太/熬药的老太太_竖版_YouTube.mp4、熬药的老太太_竖版_Instagram.mp4（1080×1920，30fps，
#       只有片尾卡的引导文字不同）、熬药的老太太_封面.jpg
# 视频的目的是把观众引到网站读小说：片尾卡放书封、书名、「52 章完结｜免费阅读」和去哪里找链接。
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
V="$HERE/videos/熬药的老太太"
if ! command -v ffmpeg >/dev/null; then
  FF=$(ls -d "$LOCALAPPDATA"/Microsoft/WinGet/Packages/Gyan.FFmpeg*/*/bin 2>/dev/null | head -1 || true)
  [ -n "$FF" ] && export PATH="$(cygpath -u "$FF" 2>/dev/null || echo "$FF"):$PATH"
fi
command -v ffmpeg >/dev/null || { echo "找不到 ffmpeg，请先安装：winget install Gyan.FFmpeg"; exit 1; }

B="$(mktemp -d)"; trap 'rm -rf "$B"' EXIT
mkdir -p "$B/fonts"; cp /c/Windows/Fonts/msyhbd.ttc /c/Windows/Fonts/malgun.ttf "$B/fonts/"   # 微软雅黑粗体（简体字幕）；Malgun 用来显示韩文
OUT="$V/熬药的老太太_竖版"
WAV="$V/01-07.wav"; LAUGH=$(ls "$V"/*possessed-laugh* 2>/dev/null | head -1 || true)
COVER="$HERE/cover.jpg"; ENDWAV="$HERE/videos/v1/01-26.wav"
for x in "$WAV" "$LAUGH" "$COVER" "$ENDWAV"; do [ -n "$x" ] && [ -f "$x" ] || { echo "缺少素材：${x:-possessed-laugh*.mp3}"; exit 1; }; done
f() { awk "BEGIN{printf \"%.3f\", $*}"; }
img() { case $1 in 00) echo "$V/00.jpg" ;; 01b) echo "$V/01b_new.jpeg" ;; *) echo "$V/$1.jpeg" ;; esac; }   # 00 是横图；01b 用新图
dur() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }

GAP=0.6         # 同一镜头里两句之间最多停多久（秒）
GAP_LONG=0.9    # 标了 + 的地方最多停多久

# ---------- 镜头表 ----------
# 编号 | 推拉：起始缩放 结束缩放 中心x 中心y（0–1）| 开口前留白 说完后留白 | 旁白在 01-07.wav 里的各段（起-止，秒）
# 各段是用 silencedetect 量出来的，换了录音要重新量。段前加 + 表示这里多停一会儿。
SHOTS=(
# 01a 一直念到「四麻子」；「熬！」（录音里最响的一下，11.83 秒）一出口才硬切 01b＋重音＋晃动。
# 01a 的说完后留白 0.29 = 「四麻子」和「熬」之间原本的停顿，保证切镜正好落在「熬」上。
# 00：「大麻子上吊，二麻子瞧。」配教室里吊着的双脚（横图，裁成竖版）；「三麻子」开口前切到 01a。
"00  1.00 1.12 .50 .00  0.00 0.45  0.00-1.90 2.09-2.51 2.77-3.03 3.34-3.68 3.83-5.20"
"01a 1.00 1.18 .90 .05  0.45 0.29  6.16-8.92 +9.92-11.54"
"01b 1.15 1.24 .50 .10  0.00 1.30  11.83-12.40"
"02  1.00 1.12 .30 .40  0.30 0.40  14.09-15.27 15.52-17.65"
"03  1.00 1.10 .60 .40  0.30 0.50  18.79-19.86 20.05-21.73"
"04  1.00 1.08 .45 .40  0.50 0.70  22.74-23.41 23.55-24.89 25.04-26.54 26.92-27.86"
"05  1.00 1.15 .55 .00  0.30 0.80  28.75-29.74 29.91-31.69"
"06  1.05 1.25 .50 .45  0.40 0.70  32.77-33.38 +33.79-35.34"
"07  1.00 1.30 .20 .10  0.30 0.40  36.05-37.63"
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
    [ -n "$prev" ] && cur=$(awk -v g="$(f "$a - $prev")" -v c=$cap -v x=$cur 'BEGIN{printf "%.3f", x + (g<c?g:c)}')
    P[$n.$i]=$cur; E[$n.$i]=$(f "$cur + $b - $a")
    CLIPS+=("$a $b $cur"); cur=${E[$n.$i]}; prev=$b; i=$((i+1))
  done
  D[$n]=$(f "$cur + $tail - $t"); t=$(f "$cur + $tail")
done
# 08：黑屏，只有笑声（笑声文件 0.48–4.12 秒有声音）
LAUGH_A=0.45; LAUGH_B=4.15; LL=$(f "$LAUGH_B - $LAUGH_A")
S[08]=$t; P[08.0]=$(f "$t + 0.10"); E[08.0]=$(f "${P[08.0]} + $LL")
D[08]=$(f "0.10 + $LL + 0.30"); t=$(f "$t + ${D[08]}")
# 片尾卡：书封＋引导文字；旁白「比鬼更可怕的东西是什么？」「答案，在最后一章。」取自 v1/01-26.wav
END_CLIPS=("172.90 176.10" "176.97 179.25")
S[end]=$t; P[end.0]=$(f "$t + 0.6"); E[end.0]=$(f "${P[end.0]} + 3.20")
P[end.1]=$(f "${E[end.0]} + 0.8"); E[end.1]=$(f "${P[end.1]} + 2.28")
D[end]=$(f "${E[end.1]} + 2.0 - $t"); TOTAL=$(f "$t + ${D[end]}")
echo "总长：${TOTAL} 秒"

# ---------- 字幕（ASS） ----------
# 只放配音字幕，画面中间偏下（从上往下约 65%），避开平台底部按钮。
ts() { awk -v x="$1" 'BEGIN{h=int(x/3600); m=int((x-h*3600)/60); s=x-h*3600-m*60; printf "%d:%02d:%05.2f", h, m, s}'; }
: > "$B/subs.tsv"
vs() { # 镜头 第几段 到第几段 样式 文字
  local st; st=$(f "${P[$1.$2]} - 0.10"); [ "$1.$2" = "00.0" ] && st=0   # 第一帧就要有字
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
Style: Sub,Microsoft YaHei,66,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,5,2,2,80,80,620,1
Style: Big,Microsoft YaHei,92,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,4,0,1,6,3,2,80,80,620,1
Style: ETitle,Microsoft YaHei,108,&H00FFFFFF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,6,0,1,5,3,5,60,60,0,1
Style: EInfo,Microsoft YaHei,52,&H00E6E6E6,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,4,2,5,60,60,0,1
Style: ECta,Microsoft YaHei,60,&H006BD3FF,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,2,0,1,4,2,5,60,60,0,1
Style: ELang,Malgun Gothic,36,&H00BBBBBB,&H00FFFFFF,&H00000000,&H96000000,0,0,0,0,100,100,2,0,1,3,1,5,60,60,0,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
EOF
vs 00  0 0 Sub '大麻子上吊，'
vs 00  1 4 Sub '二麻子瞧。'
vs 01a 0 0 Sub '三麻子买药……'
# 「四麻子熬！」从「四」开口就出现，切到 01b（「熬」）那一下字幕猛地放大再弹回
POP=$(awk -v a="${S[01b]}" -v b="${P[01a.1]}" 'BEGIN{printf "%d", (a-b+0.1)*1000}')
printf '%s\t%s\t%s\t%s\n' "$(f "${P[01a.1]} - 0.10")" "$(f "${E[01b.0]} + 0.30")" Big \
  "{\\t($POP,$((POP+1)),\\fscx150\\fscy150)\\t($((POP+1)),$((POP+180)),\\fscx100\\fscy100)}四麻子熬！" >> "$B/subs.tsv"
vs 02  0 0 Sub '一个星期前，'
vs 02  1 1 Sub '她从精神病院逃了出来'
vs 03  0 1 Sub '没人知道，她就藏在学校里'
vs 04  0 1 Sub '然后，学校的老师，'
vs 04  2 3 Sub '一个接一个地，消失了'
vs 05  0 0 Sub '有一个老师，'
vs 05  1 1 Sub '发现了正在熬药的她'
vs 06  0 1 Sub '药，还缺点材料……'
vs 07  0 0 Sub '还……还缺什么？'
vs 08  0 0 Sub '呵呵呵呵呵……'
vs end 0 0 Sub '比鬼更可怕的东西是什么？'
vs end 1 1 Sub '答案，在最后一章。'
# 字幕之间不重叠；间隔不到半秒就直接接上，免得闪。「三麻子买药……」一直留到切镜
awk -F'\t' '
  function ts(x,  h,m,s){h=int(x/3600); m=int((x-h*3600)/60); s=x-h*3600-m*60; return sprintf("%d:%02d:%05.2f",h,m,s)}
  {st[NR]=$1; en[NR]=$2; sy[NR]=$3; tx[NR]=$4}
  END{for(i=1;i<=NR;i++){e=en[i]; if(i<NR && (st[i+1]-e<0.5 || tx[i] ~ /买药/)) e=st[i+1]
      printf "Dialogue: 0,%s,%s,%s,,0,0,0,,%s\n", ts(st[i]), ts(e), sy[i], tx[i]}}' "$B/subs.tsv" >> "$B/subs.ass"
# 片尾卡文字：一直停到最后。引导文字两个平台不同（Shorts、Reels 说明里的链接都点不了）
card() { printf 'Dialogue: 1,%s,%s,%s,,0,0,0,,%s\n' "$(ts $1)" "$(ts $TOTAL)" "$2" "$3"; }
EC=$(f "${S[end]} + 0.3")
{ card $EC ETitle '{\fad(500,0)\pos(540,860)}被活埋的种子'
  card $EC EInfo  '{\fad(500,0)\pos(540,975)}全书 52 章完结｜免费阅读'
  card $EC ELang  '{\fad(500,0)\pos(540,1130)}中文 ｜ English ｜ 日本語 ｜ 한국어 ｜ Español'; } >> "$B/subs.ass"
cp "$B/subs.ass" "$B/subs_YouTube.ass"; cp "$B/subs.ass" "$B/subs_Instagram.ass"
card $EC ECta '{\fad(500,0)\pos(540,1055)}▶ 完整故事：频道主页链接' >> "$B/subs_YouTube.ass"
card $EC ECta '{\fad(500,0)\pos(540,1055)}▶ 完整故事：主页简介链接' >> "$B/subs_Instagram.ass"

# ---------- 画面 ----------
FPS=30; vin=(); vf=""; k=0
for row in "${SHOTS[@]}"; do
  set -- $row; n=$1; zs=$2; ze=$3; cx=$4; cy=$5
  N=$(awk -v d="${D[$n]}" -v r=$FPS 'BEGIN{printf "%d", d*r+0.5}'); L=$((N-1))
  vin+=(-i "$(img $n)")
  z="$zs+($ze-$zs)*on/$L"; extra=""
  src="scale=2160:3840:force_original_aspect_ratio=increase,crop=2160:3840"
  fr() { awk -v x="$1" -v r=$FPS 'BEGIN{printf "%d", x*r+0.5}'; }
  rel() { f "$1 - ${S[$n]}"; }   # 换算成镜头内的时间
  case $n in
    # 00：横图裁成竖版，以吊着的双脚为中心（横向 60% 处）。慢慢推近脚，画面像吊着的人一样轻轻摆；
    #     「二麻子」开口前光暗一下，同时跳近一步。
    00)  src="scale=-2:3840,crop=2160:3840:'iw*0.60-1080':0"
         P1=$(rel ${P[00.1]})
         z="1+0.12*on/$L+0.04*gte(on,$(fr $P1))"
         BR="0.04*sin(t*23)*sin(t*5.3)-0.55*between(t,$(f "$P1 - 0.08"),$(f "$P1 + 0.02"))-0.35*between(t,3.95,4.03)"
         extra=",crop=1040:1846:'20+16*sin(t*1.4)':'37+4*sin(t*2.8)',scale=1080:1920"
         extra+=",eq=eval=frame:brightness='$BR',vignette=angle='PI/4.5+0.08*sin(t*5)':eval=frame" ;;
    # 01A：「三麻子买药……四麻子」——
    #   ① 「四麻子」再往她脸上跳近一步；
    #   ② 灯泡明暗闪烁：一直有轻微抖动；「买药」后的停顿里灯先闪一下再几乎灭掉，「四」一出口灯猛地亮回来；
    #   ③ 轻微手持晃动＋暗角呼吸。
    01a) E5=$(rel ${E[01a.0]}); P6=$(rel ${P[01a.1]})
         z="1+0.10*on/$L+0.06*gte(on,$(fr $P6))"
         BR="0.05*sin(t*29)*sin(t*6.7)-0.50*between(t,$(f "$E5 + 0.12"),$(f "$E5 + 0.18"))"
         BR+="-0.85*between(t,$(f "$E5 + 0.32"),$(f "$P6 - 0.04"))+0.18*between(t,$(f "$P6 - 0.04"),$(f "$P6 + 0.06"))"
         BR+="-0.45*between(t,$(f "$P6 + 0.90"),$(f "$P6 + 0.96"))"
         extra=",crop=1040:1846:'20+12*sin(t*1.3)+6*sin(t*3.1)':'37+14*sin(t*1.1+1)+6*sin(t*2.7)',scale=1080:1920"
         extra+=",eq=eval=frame:brightness='$BR',vignette=angle='PI/4.5+0.08*sin(t*5)':eval=frame" ;;
    # 01B：「四」一出来就硬切，画面从 100% 猛地放大到 115%，再抖几下
    01b) z="if(lt(on,4),1+0.0375*on,1.15+0.09*(on-4)/$((L-4)))"
         extra=",crop=1040:1846:'20+18*sin(n*2.1)*max(0,1-n/14)':'37+30*cos(n*2.7)*max(0,1-n/14)',scale=1080:1920" ;;
    # 04：日光灯闪两下；最后灯一闪、全黑
    04)  DL=${D[04]}
         extra=",eq=eval=frame:brightness='-0.55*(between(t,0.05,0.12)+between(t,0.22,0.30)+between(t,$(f "$DL - 0.62"),$(f "$DL - 0.55")))-1*gte(t,$(f "$DL - 0.32"))'" ;;
    # 06：俯拍水箱，画面缓慢旋转并推近
    06)  extra=",rotate=a='0.02*t':c=black,scale=1242:2208,crop=1080:1920" ;;
    # 07：手越伸越近（越来越快）
    07)  z="$zs+($ze-$zs)*pow(on/$L,1.6)" ;;
  esac
  vf+="[$k:v]$src,"
  vf+="zoompan=z='$z':x='(iw-iw/zoom)*$cx':y='(ih-ih/zoom)*$cy':d=$N:s=1080x1920:fps=$FPS$extra,setsar=1[v$n];"
  k=$((k+1))
done
vin+=(-f lavfi -t "${D[08]}" -i "color=c=black:s=1080x1920:r=$FPS"); vf+="[$k:v]setsar=1[v08];"; k=$((k+1))
# 片尾卡：模糊放大的书封做底，上方放清晰的书封
vin+=(-loop 1 -framerate $FPS -t "${D[end]}" -i "$COVER")
vf+="[$k:v]split[c1][c2];[c1]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,gblur=sigma=40,eq=brightness=-0.32[cbg];"
vf+="[c2]scale=-2:640[cfg];[cbg][cfg]overlay=x=(W-w)/2:y=110,fade=t=in:d=0.6,setsar=1,fps=$FPS[vend];"; k=$((k+1))
cat_in=""; for row in "${SHOTS[@]}"; do set -- $row; cat_in+="[v$1]"; done
vf+="${cat_in}[v08][vend]concat=n=$(( ${#SHOTS[@]} + 2 )):v=1:a=0,format=yuv420p,subtitles=SUBFILE:fontsdir=fonts[vout];"

# ---------- 声音 ----------
ain=(); af=""; mix=""; j=$k; m=0
ms() { awk -v x="$1" 'BEGIN{printf "%d", (x<0?0:x)*1000}'; }
add() { # 文件 处理链 成片里的开始时间
  ain+=(-i "$1"); af+="[$j:a]$2,aresample=48000,adelay=$(ms $3):all=1[a$m];"; mix+="[a$m]"; j=$((j+1)); m=$((m+1)); }
sfx() { ls "$V"/*"$1"* 2>/dev/null | head -1 || true; }
opt() { [ -n "$1" ] && add "$@" || true; }   # 素材不存在就跳过
TRIM="silenceremove=start_periods=1:start_threshold=-45dB"   # 单发音效去掉开头的静音，对准时间点
len() { f "$2 - $1"; }

# 旁白：一条录音按段截出来，放到对应位置
ain+=(-i "$WAV"); NC=${#CLIPS[@]}; af+="[$j:a]asplit=$NC$(for c in $(seq 0 $((NC-1))); do printf '[w%d]' $c; done);"; j=$((j+1)); c=0
for clip in "${CLIPS[@]}"; do set -- $clip
  a=$(awk -v x="$1" 'BEGIN{x-=0.05; printf "%.3f", x<0?0:x}'); b=$(f "$2 + 0.12")
  af+="[w$c]atrim=$a:$b,asetpts=PTS-STARTPTS,afade=t=in:d=0.03,afade=t=out:st=$(f "$b - $a - 0.05"):d=0.05,aresample=48000,adelay=$(ms "$(f "$3 - ($1 - $a)")"):all=1[a$m];"
  mix+="[a$m]"; m=$((m+1)); c=$((c+1)); done
add "$LAUGH" "atrim=$LAUGH_A:$LAUGH_B,asetpts=PTS-STARTPTS,volume=1.0,afade=t=out:st=$(f "$LL - 0.1"):d=0.1" "${P[08.0]}"
i=0; for clip in "${END_CLIPS[@]}"; do set -- $clip
  add "$ENDWAV" "atrim=$1:$2,asetpts=PTS-STARTPTS,afade=t=in:d=0.03,afade=t=out:st=$(f "$2 - $1 - 0.05"):d=0.05" "$(f "${P[end.$i]} - 0.05")"; i=$((i+1)); done

S1b=${S[01b]}; S2=${S[02]}; S5=${S[05]}; S6=${S[06]}; S7=${S[07]}; S8=${S[08]}
STOP=$(f "${E[05.1]} + 0.15")       # 05「发现了正在熬药的她」说完，搅锅声戛然而止
# 01：八音盒＋搅锅＋刮铁壁，一开口就有声音；「四」那一下八音盒断掉，砸一声重音
opt "$(sfx music-box)"        "$TRIM,atrim=0:$S1b,asetpts=PTS-STARTPTS,volume=0.22,afade=t=out:st=$(f "$S1b - 0.08"):d=0.08" 0
# 片尾卡：八音盒再轻轻响起，淡出到结束
opt "$(sfx music-box)"        "$TRIM,atrim=0:${D[end]},asetpts=PTS-STARTPTS,volume=0.18,afade=t=in:d=0.8,afade=t=out:st=$(f "${D[end]} - 1.5"):d=1.5" "${S[end]}"
# 搅锅声从切到 01a（她在搅锅）开始；00 吊脚那一段只有八音盒、底噪和一声刮擦（像绳子吱呀）
S1a=${S[01a]}
opt "$(sfx stirring-the-pot)" "atrim=0:$(f "$S2 - $S1a"),asetpts=PTS-STARTPTS,volume=0.7,afade=t=in:d=0.05,afade=t=out:st=$(f "$S2 - $S1a - 0.1"):d=0.1" "$S1a"
opt "$(sfx metal-scrape)"     "$TRIM,volume=0.55" 0.05
opt "$(sfx metal-scrape)"     "$TRIM,volume=0.5" "$(f "$S1a + 0.05")"
opt "$(sfx impact-hit)"       "$TRIM,volume=1.0" "$(f "$S1b - 0.02")"
# 底噪：01–05 铺满，06 慢慢收掉，07 只剩人声
AMB=$(sfx ambient-horror)
opt "$AMB" "atrim=0:$S7,asetpts=PTS-STARTPTS,volume=0.4,afade=t=out:st=$S6:d=$(f "$S7 - $S6")" 0
opt "$(sfx metallic-door)"    "$TRIM,volume=0.8" "$(f "$S2 + 0.05")"
opt "$(sfx dog-barking)"      "$TRIM,volume=0.45" "$(f "${S[03]} + 0.3")"
# 04：电流嗡嗡＋开关咔哒（和闪灯同步）
opt "$(sfx electrical-noise)" "atrim=0:${D[04]},asetpts=PTS-STARTPTS,volume=0.35,afade=t=out:st=$(f "${D[04]} - 0.32"):d=0.05" "${S[04]}"
SW=$(sfx light-switch)
for x in 0.05 0.22 "$(f "${D[04]} - 0.62")" "$(f "${D[04]} - 0.32")"; do opt "$SW" "$TRIM,volume=0.7" "$(f "${S[04]} + $x")"; done
# 05：她还在搅；句子说完，搅锅声突然停住，只剩沸腾声
opt "$(sfx stirring-the-pot)" "atrim=3:$(f "3 + $STOP - $S5"),asetpts=PTS-STARTPTS,volume=0.7,afade=t=in:d=0.1,afade=t=out:st=$(f "$STOP - $S5 - 0.05"):d=0.05" "$S5"
opt "$(sfx metal-scrape)"     "$TRIM,volume=0.4" "$(f "$S5 + 0.2")"
# 05–06：咕嘟声越来越大，进 07 一刀切掉；06 叠一条渐强，在手伸出来时收住
GL=$(f "$S7 - $S5")
opt "$(sfx liquid-gurgling)"  "atrim=0:$GL,asetpts=PTS-STARTPTS,volume='0.25+0.9*t/$GL':eval=frame,afade=t=out:st=$(f "$GL - 0.05"):d=0.05" "$S5"
RISER=$(sfx suspense-riser)
if [ -n "$RISER" ]; then RL=$(dur "$RISER"); RD=$(f "$S7 - $S6"); RS=$(awk -v a=$RL -v b=$RD 'BEGIN{x=a-b; printf "%.3f", x<0?0:x}')
  add "$RISER" "atrim=$RS:$RL,asetpts=PTS-STARTPTS,volume=0.6,afade=t=out:st=$(f "$RL - $RS - 0.08"):d=0.08" "$S6"; fi
# 07：只有老师的声音，底下一层很轻的嗡鸣；黑屏里只剩笑声
opt "$(sfx haunting-drone)"   "atrim=0:$(f "$S8 - $S7"),asetpts=PTS-STARTPTS,volume=0.3,afade=t=in:d=0.3,afade=t=out:st=$(f "$S8 - $S7 - 0.1"):d=0.1" "$S7"
echo "混进去的音轨：$m 轨（含旁白 $NC 段）"
af+="${mix}amix=inputs=$m:normalize=0:duration=longest,apad,atrim=0:$TOTAL,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000[aout]"

# ---------- 合成 ----------
cd "$B"
for PLAT in YouTube Instagram; do
  echo "正在合成 $PLAT 版（大约需要半分钟到几分钟）……"
  ffmpeg -hide_banner -loglevel error -stats -y "${vin[@]}" "${ain[@]}" \
    -filter_complex "${vf/SUBFILE/subs_$PLAT.ass}$af" -map "[vout]" -map "[aout]" \
    -c:v libx264 -preset slow -crf 18 -profile:v high -pix_fmt yuv420p -r $FPS \
    -c:a aac -b:a 192k -ar 48000 -movflags +faststart -t "$TOTAL" out.mp4
  mv out.mp4 "${OUT}_$PLAT.mp4"
done

# 封面：01B 笑脸 + 两行大字，放在画面中间偏下（Instagram 主页网格只显示中间 3:4）
cat > cover.ass <<'EOF'
[Script Info]
PlayResX: 1080
PlayResY: 1920
ScaledBorderAndShadow: yes
[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: Big,Microsoft YaHei,124,&H00FFFFFF,&H00FFFFFF,&H00101010,&H96000000,1,0,0,0,100,100,6,0,1,9,4,5,60,60,0,1
Style: Red,Microsoft YaHei,96,&H003C3CE6,&H00FFFFFF,&H00101010,&H96000000,1,0,0,0,100,100,4,0,1,8,4,5,60,60,0,1
Style: Small,Microsoft YaHei,56,&H00D0D0D0,&H00FFFFFF,&H00000000,&H96000000,1,0,0,0,100,100,8,0,1,5,2,5,60,60,0,1
[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
Dialogue: 0,0:00:00.00,0:00:01.00,Big,,0,0,0,,{\pos(540,1110)}熬药的老太太
Dialogue: 0,0:00:00.00,0:00:01.00,Red,,0,0,0,,{\pos(540,1260)}锅里是消失的老师
Dialogue: 0,0:00:00.00,0:00:01.00,Small,,0,0,0,,{\pos(540,1380)}《被活埋的种子》
EOF
ffmpeg -hide_banner -loglevel error -y -i "$(img 01b)" \
  -vf "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,subtitles=cover.ass:fontsdir=fonts" \
  -frames:v 1 -q:v 2 "$V/熬药的老太太_封面.jpg"

echo "完成：${OUT}_YouTube.mp4"
echo "      ${OUT}_Instagram.mp4"
echo "      $V/熬药的老太太_封面.jpg"
