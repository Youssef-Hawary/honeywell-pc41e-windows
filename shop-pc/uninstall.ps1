# Removes the Hawary print agent, its printer and settings from this PC.
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}
Stop-ScheduledTask -TaskName 'Hawary Print Agent' -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName 'Hawary Print Agent' -Confirm:$false -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*HawaryPrint*agent.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Remove-Printer -Name 'Hawary Labels' -ErrorAction SilentlyContinue
Remove-Item (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp\Hawary Printer.bat') -Force -ErrorAction SilentlyContinue
Remove-Item (Join-Path $env:PUBLIC 'Desktop\Hawary Printer.bat') -Force -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*HawaryPrint*status.ps1*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Remove-Item (Join-Path $env:ProgramData 'HawaryPrint') -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "Removed. This PC no longer prints website labels." -ForegroundColor Green
Read-Host "Press Enter to close"
