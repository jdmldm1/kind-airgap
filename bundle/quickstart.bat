@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0quickstart.ps1" %*
exit /b %ERRORLEVEL%
