@echo off
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONDONTWRITEBYTECODE=1
if "%COMFY_ROOT%"=="" set COMFY_ROOT=C:\Users\trebl\AppData\Local\Comfy-Desktop
set TXT=%~1
if "%TXT%"=="" set TXT=%~dp0zh-CN\002.txt
echo 试听:只生成前 14 段(含旁白/肖津/苏梦)。请先关闭 ComfyUI。
pause >nul
"%COMFY_ROOT%\ComfyUI-Installs\ComfyUI\ComfyUI\.venv\Scripts\python.exe" "%~dp0make_audiobook_multi.py" "%TXT%" --limit 14
pause
