@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONDONTWRITEBYTECODE=1
if "%COMFY_ROOT%"=="" set COMFY_ROOT=C:\Users\trebl\AppData\Local\Comfy-Desktop
set TXT=%~1
if "%TXT%"=="" set TXT=%~dp0zh-CN\002.txt
echo 请先关闭 ComfyUI 释放显存,然后按任意键...
pause >nul
"%COMFY_ROOT%\ComfyUI-Installs\ComfyUI\ComfyUI\.venv\Scripts\python.exe" "%~dp0make_audiobook_multi.py" "%TXT%"
pause
