@echo off
title Automatsko gasenje
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -STA -ExecutionPolicy RemoteSigned -WindowStyle Hidden -File "%~dp0Gasenje.ps1" -Ukljuci
if errorlevel 1 "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -Command "Add-Type -AssemblyName System.Windows.Forms; [void][System.Windows.Forms.MessageBox]::Show('Gasenje nije ukljuceno. Proverite Gasenje.ps1 i procitajte Uputstvo.txt.')"
