@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONDONTWRITEBYTECODE=1
if "%COMFY_ROOT%"=="" set COMFY_ROOT=C:\Users\trebl\AppData\Local\Comfy-Desktop
echo 请先关闭 ComfyUI。将生成 18 种声音 x 2 版本到桌面 voice_design_samples
pause
"%COMFY_ROOT%\ComfyUI-Installs\ComfyUI\ComfyUI\.venv\Scripts\python.exe" "%~dp0design_samples.py" %*
pause
