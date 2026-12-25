@echo off
setlocal
title Scan Assistant - Installation
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Installieren.ps1"
echo.
pause
