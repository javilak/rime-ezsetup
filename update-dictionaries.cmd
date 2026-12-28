@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\update.ps1" -DictionariesOnly %*
set "setupResult=%errorlevel%"
pause
exit /b %setupResult%
