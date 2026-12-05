# -*- coding: utf-8 -*-
"""自动给章节加 【角色|情绪】 对白标签(规则法,生成初稿,需要人工抽查)。
用法: python annotate.py ../chapters/zh-CN zh-CN   (已含【的文件不会覆盖,用 --force 覆盖)
输出文件去掉标签后与原文逐字一致(脚本自检)。"""
import re, sys, glob, json, collections, argparse
from pathlib import Path
try: sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception: pass

ROSTER = ["回囡","翟佳","朱华","吴宪","王秦","索鑫","费强","老太太","贾实","杜大爷","肖津","药星","陈代鹏","张奇",
          "古晴","刘半仙","张遥","周东","王萍","黄璐","李梁","苏梦","常迪","马大花","老乔","唐穗","方楚楚","女孩"]
ROSTER.sort(key=len, reverse=True)
NAME_RE = re.compile("|".join(ROSTER))
BOUND = "。！？\n"
SFX = set("嘭嘶啪嘟哗啊呵-—～~…！!?？ ，、,.。咚砰咔嚓嗡")
EMO = [  # (正则, 情绪) 越靠前优先级越高
 (r"歇斯底里|暴怒|怒吼|吼|大骂|骂|怒|愤", "愤怒"), (r"尖叫|惊叫|嘶喊|大喊|喊道|喊", "惊恐喊叫"),
 (r"颤抖|发抖|哆嗦|牙缝|颤颤", "颤抖惊恐"), (r"惊恐|恐惧|惊慌|吓|慌", "惊恐"),
 (r"哭|哽咽|泪", "哭腔"), (r"冷笑|冷冷|冰冷|冷漠", "冰冷"), (r"低声|小声|压低|轻声|嘀咕|喃喃|悄声", "低声"),
 (r"喘着", "气喘"), (r"悠悠|幽幽|沙哑|苍老|阴森", "阴森"), (r"诡异", "诡异"), (r"神秘", "神秘"),
 (r"不耐烦", "不耐烦"), (r"尴尬", "尴尬"), (r"诧异|惊讶|瞪大|愣|不敢相信|惊奇", "惊讶"),
 (r"急切|赶紧|赶快|着急|连忙", "急切"), (r"坚定", "坚定"), (r"哀伤|悲伤|叹", "哀伤"), (r"得意", "得意"),
 (r"微笑|笑", "带笑"), (r"厌恶", "厌恶"), (r"平静|淡淡", "平静"), (r"酒气|喝", "带醉意"), (r"机械", "机械呆板"),
]
NONSPOKEN = re.compile(r"内容是|短信|微博|论坛|写着|写道|写了|标题|字条|纸条|用户名|信息|标签|字幕|广播")

def find_name(s, first=True):
    ms = NAME_RE.findall(s)
    return (ms[0] if first else ms[-1]) if ms else None

def emotion(lead, tail, inner):
    for ctx in (lead, tail):
        for rx, e in EMO:
            if re.search(rx, ctx): return e
    if re.search(r"[，、…]\s*[，、]|，，|…[^”]{0,3}…", inner) and len(inner) < 30: return "结巴紧张"
    if inner.endswith(("！","!")): return "激动"
    if inner.endswith(("？","?")): return "疑问"
    return "平静"

def annotate(text, ch, ov=None, listing=None):
    ov = ov or {}; k = 0
    def rec(g):
        if listing is not None: listing.append((ch, k, g, cur[0], cur[1], cur[2]))
    cur = ["", "", ""]
    diary = ch in ("013", "014")
    out_lines, hist, last_names = [], [], []
    stats = collections.Counter()
    for line in text.split("\n"):
        res, pos, last_q = [], 0, None
        for m in re.finditer(r"“([^”]*)”", line):
            prev = line[:m.start()].rstrip()
            inner = m.group(1)
            ok = (prev == "" or prev[-1] in "：:。！？…”）—") and inner.strip()
            if not ok and last_q and prev.endswith("，") and inner.strip():
                gap = line[last_q[0]:m.start()]          # 上一句对白之后到本句之间
                if len(gap) <= 26 and not re.search(r"[。！？“]", gap):
                    res.append((m.start(), last_q[1], last_q[2])); continue   # 同一人接着说(不占序号)
            if not ok: continue
            k += 1; cur[:] = [prev[-34:], inner[:24], line[m.end():][:14]]
            key = str(k) if str(k) in ov else next((x for x in ov if x.startswith("@") and inner.startswith(x[1:])), None)
            if key is not None:
                v = ov[key]
                if v in (None, "-"): continue
                r_, _, e_ = v.partition("|")
                res.append((m.start(), r_, e_ or emotion(clause, line[m.end():][:14], inner))); hist.append(r_); last_q = (m.end(), res[-1][1], res[-1][2]); continue
            clause = re.split(r"[。！？]", prev)[-1] if prev else ""
            clause = clause.rsplit("”", 1)[-1]
            tail_full = line[m.end():]
            tail = re.split(r"[。！？“]", tail_full)[0][:14]
            role = None
            if re.match(r"^(大|二|三|四|五|六|七|八|九)麻子", inner): role = "童谣"
            elif NONSPOKEN.search(clause) and prev.endswith(("：",":")): rec("-"); continue
            else:
                if diary and re.search(r"我[^，。]{0,4}(说|问|答)", clause): role = "古晴"
                if role is None:
                    n = find_name(clause)
                    if n: role = n
                if role is None and diary and re.search(r"(他|她)[^，。]{0,4}(说|问|答|想)", clause): role = "他"
                if role is None and prev == "" or (role is None and prev[-1:] in "。！？…”）—"):
                    n = find_name(tail) if tail else None
                    if n: role = n
                if role is None and not clause.strip() is False: pass
            if role is None:
                core = set(inner)
                if len(inner) <= 4 and core <= SFX: rec("-"); continue          # 拟声词,旁白读
                # 轮流发言: 取最近两位说话人中的"另一位"
                if len(hist) >= 2: role = hist[-2] if hist[-1] != hist[-2] else hist[-1]
                elif hist: role = hist[-1]
                elif last_names: role = last_names[-1]
                else: role = "旁白"; stats["unresolved"] += 1
                stats["turn"] += 1; TURNS.append((ch, role, prev[-18:], inner[:14], tail[:10]))
            else: stats["explicit"] += 1
            if role == "旁白":
                rec("-"); continue
            lead = clause; emo = emotion(lead, tail, inner)
            if role == "童谣": emo = "阴森空灵"
            rec(f"{role}|{emo}")
            res.append((m.start(), role, emo))
            hist.append(role); last_q = (m.end(), role, emo)
            if len(hist) > 6: hist.pop(0)
        for st, role, emo in reversed(res):
            line = line[:st] + f"【{role}|{emo}】" + line[st:]
        n = find_name(re.sub(r"“[^”]*”", "", line))
        if n and not res: last_names.append(n); last_names = last_names[-3:]; hist.clear() if len(line) > 80 else None
        out_lines.append(line)
    return "\n".join(out_lines), stats

TURNS = []
TAG = re.compile(r"【[^】]*】")
def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--list", metavar="CH_RANGE"); ap.add_argument("--ov", default="overrides.txt"); ap.add_argument("src"); ap.add_argument("dst"); ap.add_argument("--force", action="store_true"); ap.add_argument("--debug", action="store_true")
    a = ap.parse_args(); dst = Path(a.dst); dst.mkdir(exist_ok=True)
    OV = collections.defaultdict(dict)
    if Path(a.ov).exists():
        for ln in Path(a.ov).read_text(encoding="utf-8").splitlines():
            p = ln.split(None, 2)
            if len(p) == 3 and not ln.startswith("#"): OV[p[0]][p[1]] = p[2]
    if a.list:
        lo, hi = a.list.split("-")
        for f in sorted(glob.glob(str(Path(a.src) / "*.txt"))):
            ch = Path(f).stem
            if not (lo <= ch <= hi): continue
            L = []; annotate(Path(f).read_text(encoding="utf-8-sig"), ch, {}, L)
            print("##", ch)
            for c, k, g, p_, i_, t_ in L: print(f"{k} {g} ‖{p_}‖{i_}‖{t_}")
        return
    allroles = collections.Counter(); tot = collections.Counter()
    for f in sorted(glob.glob(str(Path(a.src) / "*.txt"))):
        ch = Path(f).stem; o = dst / f"{ch}.txt"
        text = Path(f).read_text(encoding="utf-8-sig")
        if o.exists() and "【" in o.read_text(encoding="utf-8") and not a.force:
            print(ch, "已有标注,跳过"); continue
        if ch in ("048","049","050","051","052"): new, st = text, collections.Counter()      # 真实案件附注,不是故事正文
        else: new, st = annotate(text, ch, OV.get(ch))
        assert TAG.sub("", new) == text, ch
        o.write_text(new, encoding="utf-8", newline="\n")
        for r in re.findall(r"【([^|】]*)\|", new): allroles[r] += 1
        tot.update(st); print(ch, dict(st))
    print(tot)
    if a.debug:
        for t in TURNS: print(t)
    print(allroles.most_common())
if __name__ == "__main__": main()
