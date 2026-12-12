# -*- coding: utf-8 -*-
"""一键出图: 自动在后台启动 ComfyUI(无界面) -> 按脚本 md 批量出图 -> 全部画完后自动关闭 ComfyUI。
你不用打开 ComfyUI 界面。如果 ComfyUI 已经在运行,就直接用它,结束时不会关掉它。

用法:
    python make_images.py 被活埋的種子\\宣传视频脚本.md                # 全部镜头
    python make_images.py 被活埋的種子\\宣传视频脚本.md --only 01,03   # 只做几个
    python make_images.py 被活埋的種子\\宣传视频脚本.md --batch 4      # 每个镜头 4 张候选
其余参数原样传给 comfyui_batch.py。图片保存在 ComfyUI-Shared\\output\\<小说文件夹名>\\
"""
import os, sys, json, time, subprocess, urllib.request, tempfile
from pathlib import Path
try: sys.stdout.reconfigure(encoding="utf-8", errors="replace")
except Exception: pass

HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get("COMFY_ROOT", r"C:\Users\trebl\AppData\Local\Comfy-Desktop"))
COMFY = ROOT / "ComfyUI-Installs/ComfyUI/ComfyUI"
SHARED = ROOT / "ComfyUI-Shared"
PY = COMFY / ".venv/Scripts/python.exe"
SERVER = "http://127.0.0.1:8188"

def up():
    try:
        urllib.request.urlopen(SERVER + "/system_stats", timeout=3); return True
    except Exception:
        return False

def queue_left():
    q = json.loads(urllib.request.urlopen(SERVER + "/queue", timeout=10).read())
    return len(q.get("queue_running", [])), len(q.get("queue_pending", []))

def main():
    args = sys.argv[1:]
    if not args:
        sys.exit(__doc__)
    proc = None
    if up():
        print("检测到 ComfyUI 已在运行,直接使用(结束后不会关闭它)。")
    else:
        yaml = Path(tempfile.gettempdir()) / "comfy_extra_paths.yaml"
        base = str(SHARED).replace("\\", "/")
        yaml.write_text(f"""comfyui:
  base_path: {base}
  checkpoints: models/checkpoints
  diffusion_models: models/diffusion_models
  unet: models/unet
  text_encoders: models/text_encoders
  clip: models/clip
  vae: models/vae
  loras: models/loras
""", encoding="utf-8")
        print("正在后台启动 ComfyUI(无界面),首次加载模型要 1-3 分钟…")
        cmd = [str(PY), str(COMFY / "main.py"), "--listen", "127.0.0.1", "--port", "8188",
               "--disable-all-custom-nodes", "--extra-model-paths-config", str(yaml),
               "--output-directory", str(SHARED / "output"), "--input-directory", str(SHARED / "input")]
        proc = subprocess.Popen(cmd, cwd=str(COMFY), stdout=open(HERE / "comfyui_headless.log", "w", encoding="utf-8"),
                                stderr=subprocess.STDOUT, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        t0 = time.time()
        while not up():
            if proc.poll() is not None:
                sys.exit(f"ComfyUI 启动失败,请看日志 {HERE / 'comfyui_headless.log'}(是否有别的 ComfyUI 占着显存?)")
            if time.time() - t0 > 400:
                proc.terminate(); sys.exit("等待 ComfyUI 启动超时。")
            time.sleep(3)
        print(f"ComfyUI 已就绪({time.time()-t0:.0f} 秒)。")
    try:
        r = subprocess.run([sys.executable, str(HERE / "comfyui_batch.py"), args[0], str(HERE / "workflow_zimage_api.json"),
                            "--no-negative", "--server", SERVER] + args[1:])
        if r.returncode != 0:
            sys.exit("加入队列失败,见上面的提示。")
        print("\n正在出图,请等待…(窗口里每 20 秒报一次进度)")
        time.sleep(3); last = None
        while True:
            run, pend = queue_left()
            if run + pend == 0:
                break
            if (run, pend) != last or True:
                print(f"  进行中 {run} 张,排队 {pend} 张")
            last = (run, pend); time.sleep(20)
        print(f"\n全部完成。图片在 {SHARED / 'output'} 下的小说文件夹里。")
    finally:
        if proc:
            proc.terminate()
            try: proc.wait(15)
            except Exception: proc.kill()
            print("已关闭后台 ComfyUI。")

if __name__ == "__main__":
    main()
