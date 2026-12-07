# -*- coding: utf-8 -*-
"""多角色有声小说生成器 (Qwen3-TTS 1.7B CustomVoice)

标注格式(见 zh-CN/002.txt):
    旁白不加标签;对白写成  【角色|情绪】“台词”
    角色音色在 roles.json 里改;情绪是自由文字,会追加到该角色的 instruct 后面。

用法:
    python make_audiobook_multi.py zh-CN/002.txt            # 全章
    python make_audiobook_multi.py zh-CN/002.txt --limit 6  # 只做前 6 段试听
    python make_audiobook_multi.py zh-CN/002.txt --dry-run  # 只解析,不加载模型
    python make_audiobook_multi.py zh-CN/002.txt --check ../chapters/zh-CN/002.txt   # 校验标注后正文与原文一致
输出: <txt 同目录>/<名字>_audio/<名字>.wav / .mp3 / .srt
"""
import argparse, hashlib, json, os, re, shutil, subprocess, sys, wave
from pathlib import Path

try:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception:
    pass

HERE = Path(__file__).resolve().parent
COMFY_ROOT = Path(os.environ.get("COMFY_ROOT", r"C:\Users\trebl\AppData\Local\Comfy-Desktop"))
PLUGIN_DIR = COMFY_ROOT / "ComfyUI-Installs/ComfyUI/ComfyUI/custom_nodes/ComfyUI-QwenTTS"
MODEL_DIR = COMFY_ROOT / "ComfyUI-Shared/models/TTS/Qwen3-TTS"

LANGUAGE = "chinese"
MAX_CHARS = 90
GAP_SAME, GAP_SWITCH, GAP_PARA, GAP_TITLE = 0.20, 0.35, 0.80, 1.40
NARRATOR = "旁白"
TAIL_PAD = 2.0   # 每章结尾留白(秒)
# design_samples.py 试听样本朗读的句子(克隆时作为参考文本)
REF_TEXT_DEFAULT = "深夜，操场上传来铲土的声音。她的座位旁边，墙里伸出了一只手。没有人敢说话。"

TAG_RE = re.compile(r"【([^|】]+)(?:\|([^】]*))?】\s*[“\"]([^”\"]*)[”\"]")
SENT_RE = re.compile(r"[^。！？!?…；;\n]+[。！？!?…；;]*[”’」』）)]*|[。！？!?…]+")


def parse(text):
    """返回 [(para_idx, role, emotion, text)], 第一行当作标题。"""
    items = []
    lines = [l.strip() for l in text.replace("\r", "").split("\n") if l.strip()]
    for pi, line in enumerate(lines):
        line = re.sub(r"^([^\s【】：，。]{1,6})：\s*(?=【\1[|】])", "", line)   # 剧本式 "回囡：" 前缀与标签重复,不念
        pos = 0
        for m in TAG_RE.finditer(line):
            pre = line[pos:m.start()].strip()
            if pre:
                items.append((pi, NARRATOR, "", pre))
            items.append((pi, m.group(1).strip(), (m.group(2) or "").strip(), m.group(3).strip()))
            pos = m.end()
        rest = line[pos:].strip()
        if rest:
            items.append((pi, NARRATOR, "", rest))
    return items


def strip_tags(text):
    return TAG_RE.sub(lambda m: "“" + m.group(3) + "”", text)


def split_long(s, limit=MAX_CHARS):
    if len(s) <= limit:
        return [s]
    out, cur = [], ""
    for sent in SENT_RE.findall(s):
        sent = sent.strip()
        if not sent:
            continue
        if len(cur) + len(sent) <= limit:
            cur += sent
        else:
            if cur:
                out.append(cur)
            while len(sent) > limit:       # 无标点的超长句硬切
                out.append(sent[:limit]); sent = sent[limit:]
            cur = sent
    if cur:
        out.append(cur)
    return out


EMO_MAP = json.loads((HERE / "emotion_map.json").read_text(encoding="utf-8"))


def pick_mode(cfg, emo):
    """决定用哪种方式生成: clone / custom / design。
    - 旁白等设了 fixed_mode 的角色固定用该方式
    - 只有设了 design_desc(你听过并认可的描述)的角色才会用 design,避免没把关过的角色声音乱飘
    - 设了 ref_sample 才能 clone,否则退回预设音色"""
    if cfg.get("fixed_mode"):                # 角色自己的固定方式(如旁白克隆)优先于全局 force_mode
        return cfg["fixed_mode"]
    if EMO_MAP.get("force_mode"):
        return EMO_MAP["force_mode"]
    mode = "design"
    if emo:
        for m in ("clone", "custom", "design"):
            if any(k in emo for k in EMO_MAP[m]):
                mode = m
                break
    if mode == "clone" and not cfg.get("ref_sample"):
        mode = "custom"
    if mode == "design" and not cfg.get("design_desc"):
        mode = "custom"
    return mode


def build_pieces(items, roles):
    pieces = []
    for pi, role, emo, txt in items:
        cfg = roles.get(role)
        if cfg is None:
            print(f"[警告] roles.json 里没有角色「{role}」,改用旁白音色")
            cfg = roles[NARRATOR]
        instruct = cfg["instruct"] + (f" 这句话的情绪：{emo}。" if emo else "")
        for part in split_long(txt):
            if re.search(r"[\w\u4e00-\u9fff]", part):
                pieces.append(dict(para=pi, role=role, emotion=emo, speaker=cfg["speaker"], instruct=instruct, text=part,
                                   mode=pick_mode(cfg, emo), ref=cfg.get("ref_sample"),
                                   ref_text=cfg.get("ref_text", REF_TEXT_DEFAULT),
                                   design=cfg.get("design_desc", "") + (f" 这句话的情绪：{emo}。" if emo else "")))
    return pieces


def fmt_srt(t):
    ms = int(round(t * 1000))
    return f"{ms//3600000:02d}:{ms//60000%60:02d}:{ms//1000%60:02d},{ms%1000:03d}"


def write_wav(path, audio, sr):
    import numpy as np
    a = np.clip(audio, -1, 1)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((a * 32767).astype("<i2").tobytes())


def read_wav(path):
    import numpy as np
    with wave.open(str(path), "rb") as w:
        sr = w.getframerate()
        return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype("float32") / 32767, sr


def resolve_ref(name):
    """找到并保存参考音频: audiobook/voices/<name>.wav,没有就从桌面 voice_design_samples 复制过来。"""
    dst = HERE / "voices" / f"{name}.wav"
    if dst.exists():
        return dst
    for d in (Path.home() / "Desktop", Path.home() / "OneDrive" / "Desktop"):
        f = d / "voice_design_samples" / f"{name}.wav"
        if f.exists():
            dst.parent.mkdir(exist_ok=True); shutil.copy(f, dst)
            print(f"已把参考音频存入 {dst}")
            return dst
    sys.exit(f"找不到参考音频 {name}.wav:请放到 {dst} ,或先运行 design_samples.bat 生成。")


def load_model(size, kind):
    sys.path.insert(0, str(PLUGIN_DIR))
    import torch
    from qwen_tts import Qwen3TTSModel
    src = MODEL_DIR / f"Qwen3-TTS-12Hz-{size}-{kind}"
    if not src.exists():
        from huggingface_hub import snapshot_download
        print(f"首次使用 {kind} 模型,正在下载…")
        snapshot_download(f"Qwen/Qwen3-TTS-12Hz-{size}-{kind}", local_dir=str(src))
    dev = "cuda:0" if torch.cuda.is_available() else "cpu"
    return Qwen3TTSModel.from_pretrained(str(src), device_map=dev, dtype=torch.bfloat16, attn_implementation="sdpa")


def synth(model, p, idx, cache_dir, prompts):
    import numpy as np, torch
    clone = p["mode"] == "clone"
    ident = {"clone": f"clone:{p['ref']}", "design": f"design:{p['design']}"}.get(p["mode"], f"{p['speaker']}|{p['instruct']}|stable2")
    key = hashlib.md5(f"{ident}|{p['text']}".encode("utf-8")).hexdigest()[:10]
    f = cache_dir / f"{idx:04d}_{key}.wav"
    if f.exists():
        return read_wav(f)
    if clone and p["ref"] not in prompts:
        prompts[p["ref"]] = model.create_voice_clone_prompt(ref_audio=str(resolve_ref(p["ref"])), ref_text=p["ref_text"])
    n = len(p["text"])
    lo, hi = max(0.3, n / 9), n / 2.2 + 1.5
    cap = int(n * 6) + 80
    best = None
    for attempt in range(3):
        torch.manual_seed(1234 + idx + attempt * 7919)
        kw = dict(max_new_tokens=cap, do_sample=True, top_p=0.95, top_k=50, temperature=0.9, repetition_penalty=1.05)
        if p["mode"] in ("clone", "custom"):     # 要音色稳: 降低随机性,所有句子用同一个种子(重试才换)
            kw.update(top_p=0.9, top_k=30, temperature=0.6)
            torch.manual_seed(1234 + attempt * 7919)
        if p["mode"] == "design":
            wavs, sr = model.generate_voice_design(text=p["text"], language=LANGUAGE, instruct=p["design"], **kw)
        elif clone:
            wavs, sr = model.generate_voice_clone(text=p["text"], language=LANGUAGE, voice_clone_prompt=prompts[p["ref"]], **kw)
        else:
            wavs, sr = model.generate_custom_voice(text=p["text"], language=LANGUAGE, speaker=p["speaker"], instruct=p["instruct"], **kw)
        a = np.asarray(wavs[0], dtype="float32").reshape(-1)
        dur = len(a) / sr
        best = (a, sr)
        if lo <= dur <= hi:
            break
        print(f"    时长 {dur:.1f}s 不合理,重试 {attempt+1}/3")
    write_wav(f, *best)
    return best


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("txt")
    ap.add_argument("--roles", default=str(HERE / "roles.json"))
    ap.add_argument("--limit", type=int, default=0, help="只做前 N 段")
    ap.add_argument("--size", default="1.7B", choices=["0.6B", "1.7B"])
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--check", metavar="ORIGINAL_TXT", help="校验去标签后与原文逐字一致")
    a = ap.parse_args()

    txt_path = Path(a.txt).resolve()
    text = txt_path.read_text(encoding="utf-8-sig")
    roles = {k: v for k, v in json.loads(Path(a.roles).read_text(encoding="utf-8")).items() if not k.startswith("_")}

    if a.check:
        orig = Path(a.check).read_text(encoding="utf-8-sig")
        norm = lambda s: re.sub(r"\s+", "", s)
        ok = norm(strip_tags(text)) == norm(orig)
        print("校验:", "标注后正文与原文一致 ✔" if ok else "不一致 ✘")
        if not ok:
            sys.exit(1)

    pieces = build_pieces(parse(text), roles)
    if a.limit:
        pieces = pieces[:a.limit]
    print(f"共 {len(pieces)} 段,角色: {sorted({p['role'] for p in pieces})}")
    if a.dry_run:
        for i, p in enumerate(pieces, 1):
            who = {"clone": f"克隆:{p['ref']}", "design": "设计"}.get(p["mode"], p["speaker"])
            print(f"{i:3d} [{p['role']}/{who}{'|'+p['emotion'] if p['emotion'] else ''}] {p['text'][:40]}")
        return

    out_dir = txt_path.parent / f"{txt_path.stem}_audio"
    cache = out_dir / "_pieces"
    cache.mkdir(parents=True, exist_ok=True)

    import numpy as np, gc, torch
    results = [None] * len(pieces)
    for kind, mode in (("CustomVoice", "custom"), ("Base", "clone"), ("VoiceDesign", "design")):   # 一次只占一个模型的显存
        idxs = [i for i, p in enumerate(pieces) if p["mode"] == mode]
        if not idxs:
            continue
        print(f"\n== 使用 {kind} 模型,{len(idxs)} 段 ==")
        model, prompts = load_model(a.size, kind), {}
        for n, i in enumerate(idxs, 1):
            p = pieces[i]
            print(f"[{n}/{len(idxs)}] {p['role']}: {p['text'][:30]}")
            results[i] = synth(model, p, i, cache, prompts)
        del model, prompts; gc.collect()
        if torch.cuda.is_available():
            torch.cuda.empty_cache()

    chunks, srt, t, sr_out, prev = [], [], 0.0, None, None
    for i, p in enumerate(pieces):
        audio, sr = results[i]
        sr_out = sr
        if prev is not None:
            gap = GAP_TITLE if prev["para"] == 0 and p["para"] != 0 else GAP_PARA if p["para"] != prev["para"] else (GAP_SWITCH if p["role"] != prev["role"] else GAP_SAME)
            chunks.append(np.zeros(int(gap * sr), dtype="float32")); t += gap
        d = len(audio) / sr
        srt.append(f"{i+1}\n{fmt_srt(t)} --> {fmt_srt(t+d)}\n{p['text']}\n")
        chunks.append(audio); t += d
        prev = p

    wav = out_dir / f"{txt_path.stem}.wav"
    chunks.append(np.zeros(int(TAIL_PAD * sr_out), dtype="float32"))     # 结尾留白,避免最后一个字被截断
    write_wav(wav, np.concatenate(chunks), sr_out)
    (out_dir / f"{txt_path.stem}.srt").write_text("\n".join(srt), encoding="utf-8")
    if shutil.which("ffmpeg"):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav), "-b:a", "128k", str(wav.with_suffix(".mp3"))])
    print(f"\n完成,总时长 {t/60:.1f} 分钟\n输出目录: {out_dir}")


if __name__ == "__main__":
    main()
