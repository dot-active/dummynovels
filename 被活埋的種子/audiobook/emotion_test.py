# -*- coding: utf-8 -*-
"""情绪对比测试: 同一个角色(苏梦)、同样 3 句不同情绪的台词,用 3 种方式各生成一次。
输出: 桌面\\emotion_test\\ 里 句子编号_方式.wav
  A_克隆  = 现在的做法(音色稳,无情绪)
  B_预设  = 预设音色 Vivian + 情绪指令
  C_设计  = 声音设计(你选的描述 + 情绪指令),音色可能随句子变化"""
import sys, gc
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import make_audiobook_multi as M
import numpy as np, torch

DESC = "十六七岁的中国女高中生，声音清亮、年轻，语速适中。"
LINES = [("1平静", "平静", "老师，我不想坐那个位置。"),
         ("2尖叫", "惊恐尖叫，声音发抖、破音", "啊——！有手，墙里有一只手！"),
         ("3低语", "小声、害怕、带哭腔", "我……我什么都没看见。")]
out = Path.home() / "Desktop" / "emotion_test"; out.mkdir(parents=True, exist_ok=True)

def save(name, wavs, sr):
    M.write_wav(out / f"{name}.wav", np.clip(np.asarray(wavs[0], dtype="float32").reshape(-1), -1, 1), sr); print("已生成", name)

def free(m):
    del m; gc.collect(); torch.cuda.is_available() and torch.cuda.empty_cache()

kw = dict(max_new_tokens=400, do_sample=True, top_p=0.95, top_k=50, temperature=0.9, repetition_penalty=1.05)
m = M.load_model("1.7B", "Base")
prompt = m.create_voice_clone_prompt(ref_audio=str(M.resolve_ref("01_少女清亮_v2")), ref_text=M.REF_TEXT_DEFAULT)
for tag, emo, text in LINES:
    torch.manual_seed(7); w, sr = m.generate_voice_clone(text=text, language="chinese", voice_clone_prompt=prompt, **kw); save(f"{tag}_A克隆", w, sr)
free(m)
m = M.load_model("1.7B", "CustomVoice")
for tag, emo, text in LINES:
    torch.manual_seed(7); w, sr = m.generate_custom_voice(text=text, language="chinese", speaker="Vivian", instruct=f"{DESC} 这句话的情绪：{emo}。", **kw); save(f"{tag}_B预设", w, sr)
free(m)
m = M.load_model("1.7B", "VoiceDesign")
for tag, emo, text in LINES:
    torch.manual_seed(7); w, sr = m.generate_voice_design(text=text, language="chinese", instruct=f"{DESC} 这句话的情绪：{emo}。", **kw); save(f"{tag}_C设计", w, sr)
free(m)
print("\n完成,文件夹:", out)
