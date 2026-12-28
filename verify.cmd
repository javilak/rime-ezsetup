@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\verify.ps1" %*
set "setupResult=%errorlevel%"
pause
exit /b %setupResult%
