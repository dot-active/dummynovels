@echo off
setlocal enabledelayedexpansion
chcp 65001 >nul
set PYTHONUTF8=1
set PYTHONDONTWRITEBYTECODE=1
if "%COMFY_ROOT%"=="" set COMFY_ROOT=C:\Users\trebl\AppData\Local\Comfy-Desktop
echo 将依次生成 001-047 章(048-052 是真实案件附注,不配音)。已生成的片段会自动跳过,可随时中断再续。请先关闭 ComfyUI。
pause
for /L %%i in (1,1,47) do (
  set "N=00%%i"
  set "N=!N:~-3!"
  echo ===== 第 !N! 章 =====
  "%COMFY_ROOT%\ComfyUI-Installs\ComfyUI\ComfyUI\.venv\Scripts\python.exe" "%~dp0make_audiobook_multi.py" "%~dp0zh-CN\!N!.txt"
)
pause
