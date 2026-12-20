@echo off
setlocal
title Instalacija automatskog gasenja
if not exist "%~dp0Podesavanje.ps1" (
    echo Prvo raspakujte ceo ZIP, pa ponovo otvorite Instaliraj.cmd.
    pause
    exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy RemoteSigned -File "%~dp0Podesavanje.ps1" -Akcija Instaliraj
if errorlevel 1 pause
