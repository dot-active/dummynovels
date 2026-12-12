@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONDONTWRITEBYTECODE=1
if "%COMFY_ROOT%"=="" set COMFY_ROOT=C:\Users\trebl\AppData\Local\Comfy-Desktop
set TXT=%~1
if "%TXT%"=="" set TXT=%~dp0..\被活埋的種子\宣传视频脚本.md
echo 请先关闭 ComfyUI 界面(释放显存)。无需打开任何东西,脚本会自动后台出图。
pause
"%COMFY_ROOT%\ComfyUI-Installs\ComfyUI\ComfyUI\.venv\Scripts\python.exe" "%~dp0make_images.py" "%TXT%" %2 %3 %4 %5 %6
pause
