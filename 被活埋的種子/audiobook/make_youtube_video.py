"""把一章有声书做成 YouTube 视频(1920x1080): 封面图 + 繁体标题 + 逐句繁体字幕 + 片头音乐。

用法(用 ComfyUI 的 python,PYTHONUTF8=1):
    python make_youtube_video.py 002                    # 生成 zh-CN/002_audio/002_youtube.mp4
    python make_youtube_video.py 002 --cover-only       # 只出封面图,先看效果
    python make_youtube_video.py 002 --brightness 0.5   # 图片更暗(1 = 原图)

需要: zh-CN/<章>_audio/ 里有 <章>.wav、<章>.srt 和 cover.jpeg(或 .jpg/.png)
      video_assets/ 里有 intro_music.mp3(片头音乐)和 intro_title.wav(「被活埋的种子。作者：屠牛老师。」的旁白)
输出: <章>_youtube.mp4、<章>_youtube_cover.jpg(可当缩略图)、<章>_zh-TW.srt

- 配音稿里没有书名那句时,自动在前面接上 intro_title.wav;已经有了(000、001)就不重复加。
- 片头音乐压在书名和章名下面,正文开始前淡出。
- 繁体取自 chapters/zh-TW。注意 audiobook 的编号比 chapters 小 1(audiobook 002 = chapters 003)。
"""
import argparse, difflib, re, shutil, subprocess, sys, tempfile, wave
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = Path(__file__).resolve().parent
CHAPTERS = HERE.parent / "chapters"
ASSETS = HERE / "video_assets"
BOOK_CN, BOOK_TW = "被活埋的种子", "被活埋的種子"
TITLE_LINE = "被活埋的种子。作者：屠牛老师。"
TITLE_GAP = 1.4        # 书名念完到章名的停顿,和 make_audiobook_multi.py 的 GAP_TITLE 一致
MUSIC_DB, MUSIC_FADE = -12, 1.5
FIXES = {"撩發動作": "撩髮動作"}   # chapters/zh-TW 里的繁体错字,只在字幕里改正(字数必须相同)
MAXC = 20              # 每行字幕最多几个字
FONT = Path(r"C:\Windows\Fonts\msjhbd.ttc")
W, H = 1920, 1080
STYLE = ("FontName=Microsoft JhengHei,Bold=1,FontSize=16,PrimaryColour=&H00F0F0F0,OutlineColour=&H00000000,"
         "BorderStyle=1,Outline=2,Shadow=1,MarginV=22")


def find_ffmpeg():
    exe = shutil.which("ffmpeg")
    if exe:
        return exe
    hits = sorted((Path.home() / "AppData/Local/Microsoft/WinGet/Packages").glob("Gyan.FFmpeg*/*/bin/ffmpeg.exe"))
    return str(hits[-1]) if hits else sys.exit("找不到 ffmpeg,请先安装: winget install Gyan.FFmpeg")


def read_text(p):
    return p.read_text(encoding="utf-8-sig")


def read_wav(p):
    with wave.open(str(p), "rb") as w:
        assert w.getnchannels() == 1 and w.getsampwidth() == 2, f"{p} 不是 16bit 单声道"
        return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2"), w.getframerate()


def parse_srt(p):
    sec = lambda s: sum(float(x) * k for x, k in zip(s.strip().replace(",", ".").split(":"), (3600, 60, 1)))
    cues = []
    for b in re.split(r"\n\s*\n", read_text(p).replace("\r", "").strip()):
        ln = b.split("\n")
        a, z = ln[1].split("-->")
        cues.append((sec(a), sec(z), "".join(ln[2:]).strip()))
    return cues


def fmt(t):
    ms = round(t * 1000)
    return f"{ms//3600000:02d}:{ms//60000%60:02d}:{ms//1000%60:02d},{ms%1000:03d}"


def to_traditional(texts, chapter):
    """按位置对齐 zh-CN / zh-TW 原文取繁体;配音稿里改过的字才退回到全书统计的单字对照。"""
    votes = defaultdict(Counter)
    for f in (CHAPTERS / "zh-CN").glob("*.txt"):
        a, b = read_text(f), read_text(CHAPTERS / "zh-TW" / f.name)
        if len(a) == len(b):
            for x, y in zip(a, b):
                votes[x][y] += 1
    cn, tw = (read_text(CHAPTERS / lang / f"{chapter}.txt") for lang in ("zh-CN", "zh-TW"))
    if len(cn) != len(tw):
        sys.exit(f"chapters/{chapter}.txt 的简体和繁体字数不同,无法对齐")
    for x, y in FIXES.items():
        tw = tw.replace(x, y)
    joined = "".join(texts)
    out = [None] * len(joined)
    for m in difflib.SequenceMatcher(None, joined, cn, autojunk=False).get_matching_blocks():
        out[m.a:m.a + m.size] = tw[m.b:m.b + m.size]
    guessed = [i for i, c in enumerate(out) if c is None]
    for i in guessed:
        c = joined[i]
        out[i] = votes[c].most_common(1)[0][0] if c in votes else c
    if guessed:
        print("原文里对不上、按单字转换的字:", "".join(out[i] for i in guessed))
    res, k = [], 0
    for t in texts:
        res.append("".join(out[k:k + len(t)])); k += len(t)
    return res


BREAK_BEFORE = ("居然", "竟然", "原來", "因為", "所以", "但是", "可是", "然後", "而且", "卻")


def spoken(s):
    return len(re.findall(r"\w", s))


def shown(s):
    return len(s.rstrip("，、；："))


def split_clause(c):
    """没有标点的超长分句: 在靠近中间的连接词前断开,找不到才从正中断。"""
    if shown(c) <= MAXC + 2:
        return [c]
    mid = shown(c) / 2
    pos = [m.start() for w in BREAK_BEFORE for m in re.finditer(w, c) if abs(m.start() - mid) <= shown(c) * 0.22]
    k = min(pos, key=lambda i: abs(i - mid)) if pos else round(mid)
    return split_clause(c[:k]) + split_clause(c[k:])


def split_lines(s):
    """返回 [[分句, ...], ...],每个内层列表是一行字幕。不跨句;行数尽量少,各行长度尽量平均。"""
    out = []
    for sent in re.split(r"(?<=[。！？…])(?![。！？…”」’』])", s):
        if not sent.strip():
            continue
        cl = [x for c in re.split(r"(?<=[；，、：])|(?<=——)", sent) if c for x in split_clause(c)]
        best = [(0, 0, [])] + [None] * len(cl)
        for j in range(1, len(cl) + 1):
            for i in range(j):
                size = shown("".join(cl[i:j]))
                if j - i == 1 or size <= MAXC:
                    n, sq, ls = best[i]
                    cand = (n + 1, sq + size ** 2, ls + [cl[i:j]])
                    if best[j] is None or cand[:2] < best[j][:2]:
                        best[j] = cand
        out += best[-1][2]
    return out


def align(clauses, t0, t1, quiet, hop):
    """整段一起对齐: 给每个分句交界选一个停顿,使各分句的语速(只算有声部分)最接近全段平均。"""
    n, lo, hi = len(clauses), int(t0 / hop), min(int(t1 / hop), len(quiet))
    if n == 1:
        return []
    voiced = np.concatenate([[0], np.cumsum(~quiet[lo:hi])]) * hop
    pauses, i = {}, lo
    while i < hi:
        j = i
        while j < hi and quiet[j]:
            j += 1
        if j - i >= 3 and i > lo and j < hi:
            pauses[j - lo] = (j - i) * hop
        i = max(j, i + 1)
    cand = sorted(set(pauses) | set(range(10, hi - lo - 5, 10)))      # 没有停顿的地方也能断,但要扣分
    pts = [0] + cand + [hi - lo]
    v = voiced[pts]
    size = np.array([max(1, spoken(c)) for c in clauses], float)
    want = size * v[-1] / size.sum()
    cost = np.full((n + 1, len(pts)), np.inf)
    back = np.zeros((n + 1, len(pts)), int)
    cost[0, 0] = 0
    for k in range(1, n + 1):
        strong = clauses[k - 1][-1] in "。！？…”"
        for q in ([len(pts) - 1] if k == n else range(1, len(pts) - 1)):
            got = v[q] - v[:q]
            c = cost[k - 1, :q] + (got - want[k - 1]) ** 2 / (0.10 * want[k - 1] + 0.03) + np.where(got < 0.08 * size[k - 1], 20, 0)
            if k < n:
                full = 0.5 if strong else 0.3
                c = c + (3.0 if strong else 2.0) * (1 - min(pauses.get(pts[q], 0), full) / full)
            back[k, q] = int(np.argmin(c)); cost[k, q] = c[back[k, q]]
    cuts, q = [], len(pts) - 1
    for k in range(n, 1, -1):
        q = back[k, q]
        cuts.append((lo + pts[q]) * hop - (0.05 if pts[q] in pauses else 0))
    return cuts[::-1]


def make_lines(cues, audio, sr):
    hop = 0.02
    n = int(sr * hop)
    x = audio[:len(audio) // n * n].reshape(-1, n).astype("float32") / 32768
    quiet = np.sqrt((x ** 2).mean(1)) < 10 ** (-40 / 20)
    res = []
    for t0, t1, text in cues:
        lines = split_lines(text)
        cuts = [t0] + align([c for ln in lines for c in ln], t0, t1, quiet, hop) + [t1]
        k = 0
        for ln in lines:
            res.append((cuts[k], cuts[k + len(ln)], "".join(ln).rstrip("，、；：")))
            k += len(ln)
    for a, b, t in res:
        if spoken(t) / (b - a) > 7.5:
            print(f"注意: 这行字幕可能没对准 {fmt(a)} {b - a:.2f}s {t}")
    return res


def make_cover(src, out, title, sub, brightness):
    img = Image.open(src).convert("RGB")
    s = max(W / img.width, H / img.height)
    img = img.resize((round(img.width * s), round(img.height * s)), Image.LANCZOS)
    x, y = (img.width - W) // 2, (img.height - H) // 2
    a = np.asarray(img.crop((x, y, x + W, y + H))).astype("float32") * brightness
    ramp = np.clip(np.arange(W) / (W * 0.62), 0, 1)
    a *= (0.30 + 0.70 * ramp ** 1.6)[None, :, None]            # 左边再压暗,文字更清楚
    img = Image.fromarray(a.clip(0, 255).astype("uint8")).convert("RGBA")

    X, Y1, maxw = 110, 330, 860

    def fit(text, size):
        while ImageFont.truetype(str(FONT), size).getlength(text) > maxw:
            size -= 2
        return ImageFont.truetype(str(FONT), size)
    ft, fs = fit(title, 140), fit(sub, 72)
    Y2 = Y1 + 200
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(glow).text((X, Y1), title, font=ft, fill=(150, 0, 0, 255))
    glow = glow.filter(ImageFilter.GaussianBlur(14))
    img = Image.alpha_composite(Image.alpha_composite(img, glow), glow)
    d = ImageDraw.Draw(img)
    d.text((X, Y1), title, font=ft, fill=(236, 230, 222), stroke_width=3, stroke_fill=(20, 0, 0))
    d.line([(X + 4, Y2 - 30), (X + ft.getlength(title), Y2 - 30)], fill=(160, 20, 20), width=4)
    d.text((X, Y2), sub, font=fs, fill=(225, 220, 215), stroke_width=2, stroke_fill=(0, 0, 0))
    img.convert("RGB").save(out, quality=95)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("chapter", help="audiobook 编号,如 002")
    ap.add_argument("--brightness", type=float, default=0.65, help="图片亮度,1 = 原图")
    ap.add_argument("--cover-only", action="store_true")
    a = ap.parse_args()

    no = f"{int(a.chapter):03d}"
    d = HERE / "zh-CN" / f"{no}_audio"
    cover = next((d / f"cover{e}" for e in (".jpeg", ".jpg", ".png") if (d / f"cover{e}").exists()), None)
    need = [d / f"{no}.wav", d / f"{no}.srt", ASSETS / "intro_music.mp3", ASSETS / "intro_title.wav"]
    missing = [str(p) for p in need if not p.exists()] + ([] if cover else [str(d / "cover.jpeg")])
    if missing:
        sys.exit("缺少文件:\n" + "\n".join(missing))

    cues = parse_srt(d / f"{no}.srt")
    audio, sr = read_wav(d / f"{no}.wav")
    if not cues[0][2].startswith(BOOK_CN):
        head, sr2 = read_wav(ASSETS / "intro_title.wav")
        assert sr == sr2, "片头旁白和正文采样率不同"
        shift = len(head) / sr + TITLE_GAP
        audio = np.concatenate([head, np.zeros(int(TITLE_GAP * sr), "<i2"), audio])
        cues = [(0.0, len(head) / sr, TITLE_LINE)] + [(x + shift, y + shift, t) for x, y, t in cues]

    tw = to_traditional([c[2] for c in cues[1:]], f"{int(no) + 1:03d}")
    cues = [(*cues[0][:2], TITLE_LINE.replace("种", "種").replace("师", "師"))] + [(x, y, t) for (x, y, _), t in zip(cues[1:], tw)]
    body = cues[2][0]
    out_cover = d / f"{no}_youtube_cover.jpg"
    make_cover(cover, out_cover, BOOK_TW, cues[1][2], a.brightness)
    print("封面:", out_cover, "|", cues[1][2])
    if a.cover_only:
        return

    lines = make_lines(cues, audio, sr)
    srt = "".join(f"{i}\n{fmt(x)} --> {fmt(y)}\n{t}\n\n" for i, (x, y, t) in enumerate(lines, 1))
    (d / f"{no}_zh-TW.srt").write_text(srt, encoding="utf-8", newline="\n")
    dur = len(audio) / sr
    print(f"字幕 {len(lines)} 行,正文从 {body:.2f}s 开始,总长 {dur:.1f}s")

    with tempfile.TemporaryDirectory() as tmp:       # 字幕滤镜用相对路径,避开 Windows 盘符冒号的转义
        tmp = Path(tmp)
        (tmp / "fonts").mkdir(); shutil.copy(FONT, tmp / "fonts")
        (tmp / "sub.srt").write_text(srt, encoding="utf-8", newline="\n")
        with wave.open(str(tmp / "voice.wav"), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(audio.tobytes())
        af = "aformat=sample_rates=44100:channel_layouts=stereo"
        fc = (f"[0:v]subtitles=sub.srt:fontsdir=fonts:force_style='{STYLE}'[v];[1:a]{af}[n];"
              f"[2:a]volume={MUSIC_DB}dB,atrim=0:{body:.3f},afade=t=out:st={body - MUSIC_FADE:.3f}:d={MUSIC_FADE},{af}[m];"
              f"[n][m]amix=inputs=2:duration=first:normalize=0[a]")
        subprocess.run([find_ffmpeg(), "-y", "-hide_banner", "-loglevel", "error", "-loop", "1", "-framerate", "24", "-i", str(out_cover),
                        "-i", "voice.wav", "-i", str(ASSETS / "intro_music.mp3"), "-filter_complex", fc, "-map", "[v]", "-map", "[a]",
                        "-c:v", "libx264", "-preset", "medium", "-tune", "stillimage", "-crf", "20", "-pix_fmt", "yuv420p",
                        "-c:a", "aac", "-b:a", "192k", "-t", f"{dur:.3f}", "-movflags", "+faststart", str(d / f"{no}_youtube.mp4")],
                       cwd=tmp, check=True)
    print("完成:", d / f"{no}_youtube.mp4")


if __name__ == "__main__":
    main()
