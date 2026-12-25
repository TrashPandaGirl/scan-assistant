@echo off
setlocal
title Scan Assistant - Diagnose
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Diagnose.ps1"
echo.
pause
