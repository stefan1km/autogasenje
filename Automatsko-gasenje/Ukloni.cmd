@echo off
setlocal
title Uklanjanje automatskog gasenja
if not exist "%~dp0Podesavanje.ps1" (
    echo Prvo raspakujte ceo ZIP, pa ponovo otvorite Ukloni.cmd.
    pause
    exit /b 1
)
cd /d "%TEMP%"
(
    "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Podesavanje.ps1" -Akcija Ukloni
    if errorlevel 1 pause
    exit /b
)
