# -*- coding: utf-8 -*-
"""批量生成 Voice Design 试听样本: 每个描述出 2 个版本(不同随机种子)。
输出到 桌面\\voice_design_samples\\NN_名称_v1.wav。挑中的文件改名/复制到 audiobook\\voices\\角色名.wav,
并在 roles.json 里给该角色加 "ref_audio" 和 "ref_text"(见 README)。
用法: python design_samples.py [--only 名称关键字]"""
import os, sys, argparse
from pathlib import Path
try: sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception: pass
COMFY_ROOT = Path(os.environ.get("COMFY_ROOT", r"C:\Users\trebl\AppData\Local\Comfy-Desktop"))
PLUGIN_DIR = COMFY_ROOT / "ComfyUI-Installs/ComfyUI/ComfyUI/custom_nodes/ComfyUI-QwenTTS"
MODEL_DIR = COMFY_ROOT / "ComfyUI-Shared/models/TTS/Qwen3-TTS"
TEXT = "深夜，操场上传来铲土的声音。她的座位旁边，墙里伸出了一只手。没有人敢说话。"
VOICES = [
 ("少女清亮", "十六七岁的中国女高中生，声音清亮、年轻，语速适中。"),
 ("少女怯懦", "十五岁的胆小女孩，声音细小、发抖、带哭腔。"),
 ("少女冷淡", "十七岁的冷淡女生，声音平、低、不爱说话。"),
 ("少年老实", "十六岁的老实男生，声音略粗、憨厚、语速慢。"),
 ("少年叛逆", "十七岁的叛逆男生，声音有点痞、带不耐烦。"),
 ("青年男声", "二十多岁的年轻男人，声音明亮干净、有活力。"),
 ("中年男沉稳", "四十岁的中年男人，声音低沉、沉稳、有威严。"),
 ("中年男沙哑", "五十岁的男人，声音沙哑、疲惫、烟嗓。"),
 ("老年男", "七十岁的老爷爷，声音苍老、缓慢、气息不足。"),
 ("青年女温柔", "二十多岁的温柔女声，轻柔、亲切。"),
 ("中年女冷硬", "四十多岁的严厉女教师，声音冷硬、干脆、不带感情。"),
 ("中年女慈祥", "四十多岁的妈妈，声音温暖、略带担忧。"),
 ("老年女", "七十多岁的老奶奶，声音沙哑苍老、慢吞吞、带点阴森。"),
 ("幽灵少女", "幽幽的少女声音，空灵、阴冷、气若游丝，像在耳边低语。"),
 ("小男孩", "八岁的小男孩，声音稚嫩、好奇、天真。"),
 ("小女孩", "八岁的小女孩，声音稚嫩、细软、天真。"),
 ("恐怖旁白男", "低沉缓慢的男声旁白，讲恐怖故事，压低嗓音、略带紧张。"),
 ("恐怖旁白女", "低沉缓慢的女声旁白，讲恐怖故事，压低嗓音、略带紧张。"),
]
def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--only", default="")
    a = ap.parse_args()
    sys.path.insert(0, str(PLUGIN_DIR))
    import torch, numpy as np, wave
    from qwen_tts import Qwen3TTSModel
    src = MODEL_DIR / "Qwen3-TTS-12Hz-1.7B-VoiceDesign"
    if not src.exists():
        from huggingface_hub import snapshot_download
        print("下载 VoiceDesign 模型…"); snapshot_download("Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign", local_dir=str(src))
    m = Qwen3TTSModel.from_pretrained(str(src), device_map="cuda:0" if torch.cuda.is_available() else "cpu",
                                      dtype=torch.bfloat16, attn_implementation="sdpa")
    out = Path.home() / "Desktop" / "voice_design_samples"; out.mkdir(parents=True, exist_ok=True)
    for i, (name, desc) in enumerate(VOICES, 1):
        if a.only and a.only not in name: continue
        for v in (1, 2):
            torch.manual_seed(100 * i + v)
            wavs, sr = m.generate_voice_design(text=TEXT, language="chinese", instruct=desc,
                                               max_new_tokens=512, do_sample=True, repetition_penalty=1.05)
            x = np.clip(np.asarray(wavs[0], dtype="float32").reshape(-1), -1, 1)
            f = out / f"{i:02d}_{name}_v{v}.wav"
            with wave.open(str(f), "wb") as w:
                w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes((x*32767).astype("<i2").tobytes())
            print("已生成", f.name)
    print("\n完成,文件夹:", out)
main()
