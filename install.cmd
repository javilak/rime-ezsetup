@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\install.ps1" %*
set "setupResult=%errorlevel%"
pause
exit /b %setupResult%
