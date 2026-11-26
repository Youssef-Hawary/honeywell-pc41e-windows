@echo off
rem Opens the Hawary printer status window
if exist "%ProgramData%\HawaryPrint\status.ps1" (
  start "Hawary Printer" powershell -NoProfile -ExecutionPolicy Bypass -File "%ProgramData%\HawaryPrint\status.ps1"
) else (
  echo Not installed yet. Run INSTALL.bat first.
  pause
)
