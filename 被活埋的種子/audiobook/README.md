# 《被活埋的种子》有声小说(多角色配音)

本文件夹与 `chapters/` 平级,存放配音用的标注文本、角色音色表、脚本和生成的音频。原文 `chapters/` 不改动。

- `zh-CN/002.txt` —— 第一章《靠墙第二座》的配音稿(正文与原文一致,只加了对白标签)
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
