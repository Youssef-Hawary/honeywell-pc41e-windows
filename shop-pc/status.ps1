# Hawary shop printer - status window.
# Only shows what the background print program is doing. Closing it does NOT stop printing.

$Host.UI.RawUI.WindowTitle = 'Hawary Printer'
try { $Host.UI.RawUI.WindowSize = New-Object Management.Automation.Host.Size(70, 24) } catch { }
$Dir = Join-Path $env:ProgramData 'HawaryPrint'
$StatusFile = Join-Path $Dir 'status.json'
$Log = Join-Path $Dir 'agent.log'

function Line($text, $color) { Write-Host $text -ForegroundColor $color }

while ($true) {
    $s = $null
    try { $s = Get-Content $StatusFile -Raw -ErrorAction Stop | ConvertFrom-Json } catch { }
    $age = if ($s) { ((Get-Date) - [datetime]::ParseExact($s.time, 'yyyy-MM-dd HH:mm:ss', $null)).TotalSeconds } else { 9999 }

    Clear-Host
    Line '  ==============================================' DarkGray
    Line '        HAWARY SHOP PRINTER  (Honeywell PC41E-D)' Yellow
    Line '  ==============================================' DarkGray
    Write-Host ''

    if (-not (Test-Path $Dir)) {
        Line '  [X] Not installed. Run INSTALL.bat first.' Red
    } elseif ($age -gt 70) {
        Line '  [X] Print program is NOT running' Red
        Line '      Restart this PC. If it stays red, run INSTALL.bat again.' Gray
    } else {
        if ($s.connected) { Line '  [OK] Connected to the print website' Green }
        else { Line '  [X]  No internet / website not reachable' Red
               if ($s.lastError) { Line "       $($s.lastError)" DarkGray } }

        switch -Wildcard ($s.printer) {
            'printer ready'     { Line '  [OK] Printer ready' Green }
            'printer unplugged' { Line '  [!]  Printer unplugged or turned off' Yellow
                                  Line '       Labels will wait and print when it is back.' Gray }
            default             { Line "  [!]  $($s.printer)" Yellow }
        }
    }

    Write-Host ''
    Line '  Last labels:' Cyan
    $done = @()
    try { $done = Get-Content $Log -Tail 300 -ErrorAction Stop | Where-Object { $_ -match '  done ' } | Select-Object -Last 8 } catch { }
    if (-not $done) { Line '   (none yet)' DarkGray }
    foreach ($d in $done) {
        if ($d -match '^(\S+) (\d\d:\d\d):\d\d\s+done \S+ ok=(\w+)\s*(.*)$') {
            if ($Matches[3] -eq 'True') { Line ("   {0} {1}   printed" -f $Matches[1], $Matches[2]) Green }
            else { Line ("   {0} {1}   FAILED  {2}" -f $Matches[1], $Matches[2], $Matches[4]) Red }
        }
    }

    Write-Host ''
    Line '  Send labels from: the print website (any phone or laptop).' DarkGray
    Line '  You can close this window - printing keeps working.' DarkGray
    Start-Sleep -Seconds 3
}
