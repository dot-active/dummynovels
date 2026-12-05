# 《被活埋的种子》有声小说(多角色配音)

本文件夹与 `chapters/` 平级,存放配音用的标注文本、角色音色表、脚本和生成的音频。原文 `chapters/` 不改动。

- `zh-CN/001.txt … 052.txt` —— 全书配音稿(正文与 `chapters/zh-CN` 逐字一致,只加了对白标签;002 为手工标注,其余为规则脚本初稿+我逐句审核修正)。048–052 是真实案件附注,不是故事,未加标签、不用配音
- `roles.json` —— 角色 → 音色(Qwen3-TTS 预设)+ 基础语气。想换音色只改这里
- `make_audiobook_multi.py` —— 生成脚本;`run_multi.bat` 全章,`test_multi.bat` 只试听前 14 段(可把 txt 拖到 bat 上)
- 音频输出到 `zh-CN/002_audio/`(`002.wav`、`002.mp3`、`002.srt` 字幕,`_pieces/` 是断点续做的缓存)

## 标注格式
旁白不加标签;对白写成 `【角色|情绪】“台词”`,情绪是自由文字(如 小声委屈、惊恐尖叫、冰冷严厉)。
新角色先在 `roles.json` 加一行;没登记的角色会回退成旁白音色。

## 运行(Windows,RTX 显卡,先关掉 ComfyUI)
1. `git pull` 取得本文件夹
2. 双击 `test_multi.bat` 试听,满意后双击 `run_multi.bat`
3. ComfyUI 不在默认位置时,先设环境变量 `COMFY_ROOT`

预设音色里中文可用:Uncle_Fu(低沉男)、Vivian(清亮女)、Serena(温柔女)、Dylan(北京男)、Eric(四川男)。

## 标注是怎么来的 / 怎么改
- `annotate.py` 自动给对白找说话人和情绪,`overrides.txt` 记录人工修正(`章 序号 角色|情绪`,或 `章 @台词开头 角色|情绪`,`-` 表示不是对白)。
- 改完后重新生成:`python annotate.py ../chapters/zh-CN zh-CN --force`(注意 002 是手工稿,会被覆盖,先备份或把 002 的修正也写进 overrides)。
- 仍可能有个别说话人判错(尤其多人对话里无提示的句子),听到不对的告诉我章号和句子,或直接在 txt 里改 `【角色|情绪】`。
- `run_all_multi.bat` 依次生成 001–047 章。全书约 7.5 万字,按单章约 1 小时(1.7B,RTX 5060)估算需要挂机很久,建议先 `test_multi.bat` 定好音色再全量跑。
