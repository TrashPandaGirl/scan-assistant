@echo off
setlocal
title Scan Assistant - Selbsttest
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Selbsttest.ps1"
echo.
pause
