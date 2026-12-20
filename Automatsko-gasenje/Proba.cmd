@echo off
title Provera aktivnosti - bez gasenja
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "%~dp0Gasenje.ps1" -Proba
if errorlevel 1 "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -Command "Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show('Proba nije pokrenuta. Proverite Gasenje.ps1 i procitajte Uputstvo.txt.')"
