@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0teardown.ps1" %*
exit /b %ERRORLEVEL%
