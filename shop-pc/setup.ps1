# One-time setup for the shop PC (IdeaPad Duet / any Windows 10/11 PC).
# Run INSTALL.bat - it starts this script as administrator.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    exit
}

function Step($t) { Write-Host ""; Write-Host "== $t" -ForegroundColor Cyan }
function Ok($t) { Write-Host "   OK  $t" -ForegroundColor Green }
function Fail($t) { Write-Host "   !!  $t" -ForegroundColor Red; Read-Host "Press Enter to close"; exit 1 }

$Here = Split-Path -Parent $PSCommandPath
$Dir = Join-Path $env:ProgramData 'HawaryPrint'
$PrinterName = 'Hawary Labels'
$TaskName = 'Hawary Print Agent'
Get-ChildItem $Here | Unblock-File -ErrorAction SilentlyContinue

Write-Host "Hawary shop printer setup" -ForegroundColor Yellow
Write-Host "This PC will print the labels you send from the print website."

# 1. Website + password -> agent key
Step "Connect to the print website"
$link = (Read-Host "Print website link (for example  something.duckdns.org/print)").Trim()
if ($link -notmatch '^https?://') { $link = "https://$link" }
$url = $link.TrimEnd('/')
if ($url -notmatch '/print$') { $url = "$url/print" }
$token = $null
for ($try = 1; -not $token -and $try -le 3; $try++) {
    $sec = Read-Host "Password (same one you use on the website)" -AsSecureString
    $pw = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
    try {
        $r = Invoke-RestMethod -Method Post -Uri "$url/api/pair" -Body @{ password = $pw } -TimeoutSec 30
        $token = $r.token
    } catch {
        Write-Host "   Wrong password or no internet. Try again." -ForegroundColor Red
    }
}
if (-not $token) { Fail "Could not connect. Check the link, the password and the Wi-Fi." }
Ok "connected to $url"

# 2. Printer plugged in?
Step "Printer"
function Find-Honeywell { Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -like 'USB\VID_0C2E&PID_FE3F*' } }
while (-not (Find-Honeywell)) {
    Read-Host "   Plug the Honeywell into this PC by USB, turn it on, then press Enter"
}
Ok "Honeywell PC41E-D found"

# 3. Which USB port did Windows give it?  (stored by usbprint under the printer port device class)
$port = $null
$cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\DeviceClasses\{28d78fad-5a12-11d1-ae5b-0000f803a8c2}'
Get-ChildItem $cls -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match 'VID_0C2E&PID_FE3F' } | ForEach-Object {
    $dp = Join-Path $_.PSPath '#\Device Parameters'
    $v = Get-ItemProperty $dp -ErrorAction SilentlyContinue
    if ($v -and $v.'Port Number') { $port = '{0}{1:000}' -f $v.'Base Name', $v.'Port Number' }
}
$existing = Get-Printer -ErrorAction SilentlyContinue | Where-Object { $_.Name -match 'Honeywell|PC41E' -and $_.Name -ne $PrinterName } | Select-Object -First 1
if (-not $port -and $existing) { $port = $existing.PortName }
if (-not $port) {
    $port = (Get-PrinterPort | Where-Object { $_.Name -like 'USB*' } | Sort-Object Name | Select-Object -Last 1).Name
}
if (-not $port) { Fail "Windows has not made a USB port for the printer. Unplug it, plug it back in, wait 30 seconds and run INSTALL again." }
Ok "printer is on port $port"

# 4. Printer queue that passes labels straight through (RAW). Windows' own Generic / Text Only driver.
Step "Add printer '$PrinterName'"
try {
    Add-PrinterDriver -Name 'Generic / Text Only' -ErrorAction Stop
    if (Get-Printer -Name $PrinterName -ErrorAction SilentlyContinue) { Remove-Printer -Name $PrinterName }
    Add-Printer -Name $PrinterName -DriverName 'Generic / Text Only' -PortName $port
    Ok "added"
} catch {
    if ($existing) {
        $PrinterName = $existing.Name
        Ok "using the existing printer '$PrinterName'"
    } else {
        Fail "Could not add the printer: $($_.Exception.Message)"
    }
}

# 5. Install the agent
Step "Install the print program"
New-Item -ItemType Directory -Force -Path $Dir | Out-Null
Copy-Item (Join-Path $Here 'agent.ps1') (Join-Path $Dir 'agent.ps1') -Force
Copy-Item (Join-Path $Here 'status.ps1') (Join-Path $Dir 'status.ps1') -Force
@{ url = $url; token = $token; printer = $PrinterName } | ConvertTo-Json | Set-Content (Join-Path $Dir 'agent.json') -Encoding UTF8
# folder: everyone can read the status/log (for the status window); the key file: admins only
icacls $Dir /inheritance:r /grant:r 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' '*S-1-5-32-545:(OI)(CI)RX' | Out-Null
icacls (Join-Path $Dir 'agent.json') /inheritance:r /grant:r 'SYSTEM:F' 'Administrators:F' | Out-Null

$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Dir\agent.ps1`""
$trigger = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable
Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings | Out-Null
Start-ScheduledTask -TaskName $TaskName
Ok "starts by itself every time this PC turns on (no login needed)"

# status window: opens at every login + a desktop shortcut to open it anytime
$bat = "@echo off`r`nstart `"Hawary Printer`" powershell -NoProfile -ExecutionPolicy Bypass -File `"$Dir\status.ps1`"`r`n"
$startup = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\StartUp\Hawary Printer.bat'
$desktop = Join-Path $env:PUBLIC 'Desktop\Hawary Printer.bat'
foreach ($f in @($startup, $desktop)) { [IO.File]::WriteAllText($f, $bat) }
Ok "status window opens at login; 'Hawary Printer' shortcut is on the desktop"

# 6. Never sleep while charging; closing the cover/keyboard does nothing
Step "Power"
$ErrorActionPreference = 'Continue'
powercfg /change standby-timeout-ac 0 | Out-Null
powercfg /change hibernate-timeout-ac 0 | Out-Null
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0 | Out-Null
powercfg /setactive SCHEME_CURRENT | Out-Null
Ok "won't sleep while on the charger"

# 7. Check it is talking to the website
Step "Checking"
Start-Sleep -Seconds 12
$log = Join-Path $Dir 'agent.log'
if (Test-Path $log) { Get-Content $log -Tail 3 | ForEach-Object { Write-Host "   $_" } }
if ((Test-Path $log) -and -not (Select-String -Path $log -Pattern 'error' -Quiet)) {
    Ok "running"
} else {
    Write-Host "   Check $log if labels don't print." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "DONE. Keep this PC on the charger, on the shop Wi-Fi, with the printer plugged in." -ForegroundColor Green
Write-Host "Labels sent on the print website now print here."
Start-Process -FilePath $desktop
Read-Host "Press Enter to close"
