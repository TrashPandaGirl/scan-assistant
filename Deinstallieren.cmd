@echo off
setlocal
title Scan Assistant - Deinstallation
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Deinstallieren.ps1"
if errorlevel 1 echo Deinstallation konnte nicht vollstaendig abgeschlossen werden.
echo.
pause
