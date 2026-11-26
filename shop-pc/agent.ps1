# Hawary shop print agent (Windows).
# Waits for labels from the print website and sends them straight to the
# Honeywell PC41E-D as ZPL (raw), so no Honeywell driver is needed.
# Installed by setup.ps1 as a startup task running as SYSTEM.

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Dir = Join-Path $env:ProgramData 'HawaryPrint'
$Cfg = Get-Content (Join-Path $Dir 'agent.json') -Raw | ConvertFrom-Json
$Log = Join-Path $Dir 'agent.log'

function Log($msg) {
    if ((Test-Path $Log) -and (Get-Item $Log).Length -gt 1MB) { Move-Item $Log "$Log.old" -Force }
    Add-Content -Path $Log -Value ("{0}  {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $msg)
}

$StatusFile = Join-Path $Dir 'status.json'
$script:lastJob = ''; $script:lastErr = ''
function Save-Status($connected, $printer) {
    try {
        @{ time = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'); connected = $connected; printer = $printer;
           lastJob = $script:lastJob; lastError = $script:lastErr } |
            ConvertTo-Json -Compress | Set-Content -Path $StatusFile -Encoding UTF8
    } catch { }
}

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class RawPrinter {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public class DOCINFO { public string pDocName; public string pOutputFile; public string pDataType; }
    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool OpenPrinter(string name, out IntPtr h, IntPtr defaults);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool ClosePrinter(IntPtr h);
    [DllImport("winspool.drv", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern int StartDocPrinter(IntPtr h, int level, [In] DOCINFO di);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool EndDocPrinter(IntPtr h);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool StartPagePrinter(IntPtr h);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool EndPagePrinter(IntPtr h);
    [DllImport("winspool.drv", SetLastError = true)] static extern bool WritePrinter(IntPtr h, byte[] b, int n, out int written);
    public static int Send(string printer, string doc, byte[] data) {
        IntPtr h;
        if (!OpenPrinter(printer, out h, IntPtr.Zero)) throw new Exception("OpenPrinter failed: " + Marshal.GetLastWin32Error());
        try {
            var di = new DOCINFO { pDocName = doc, pDataType = "RAW" };
            int job = StartDocPrinter(h, 1, di);
            if (job == 0) throw new Exception("StartDocPrinter failed: " + Marshal.GetLastWin32Error());
            try {
                StartPagePrinter(h);
                int written;
                if (!WritePrinter(h, data, data.Length, out written) || written != data.Length)
                    throw new Exception("WritePrinter failed: " + Marshal.GetLastWin32Error());
                EndPagePrinter(h);
            } finally { EndDocPrinter(h); }
            return job;
        } finally { ClosePrinter(h); }
    }
}
"@

function Get-PrinterState {
    $dev = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.InstanceId -like 'USB\VID_0C2E&PID_FE3F*' }
    if (-not $dev) { return 'printer unplugged' }
    $p = Get-Printer -Name $Cfg.printer -ErrorAction SilentlyContinue
    if (-not $p) { return 'printer missing (run INSTALL again)' }
    return 'printer ready'
}

function Wait-Printed($jobId) {
    # wait until Windows has handed the job to the printer
    for ($i = 0; $i -lt 45; $i++) {
        $j = Get-PrintJob -PrinterName $Cfg.printer -ErrorAction SilentlyContinue | Where-Object { $_.Id -eq $jobId }
        if (-not $j) { return @($true, '') }
        if ("$($j.JobStatus)" -match 'Error|Offline|PaperOut|Blocked') {
            return @($false, "printer problem: $($j.JobStatus)")
        }
        Start-Sleep -Seconds 2
    }
    return @($false, 'still waiting in Windows printer queue (paper/cover?)')
}

$headers = @{ Authorization = "Bearer $($Cfg.token)"; 'X-Agent-Name' = 'shop-pc' }
Log "agent up -> $($Cfg.url) printer '$($Cfg.printer)'"
$backoff = 3
$pstate = 'starting'
while ($true) {
    try {
        $pstate = Get-PrinterState
        $headers['X-Printer-State'] = $pstate
        $r = Invoke-WebRequest -UseBasicParsing -Uri "$($Cfg.url)/api/next?wait=25&format=zpl" -Headers $headers -TimeoutSec 45
        $backoff = 3
        $script:lastErr = ''
        Save-Status $true $pstate
        if ($r.StatusCode -eq 200) {
            $id = @($r.Headers['X-Job-Id'])[0]
            $bytes = [byte[]]$r.Content
            Log "job $id  $($bytes.Length) bytes"
            try {
                $winJob = [RawPrinter]::Send($Cfg.printer, "label $id", $bytes)
                $res = Wait-Printed $winJob
            } catch {
                $res = @($false, $_.Exception.Message)
            }
            Log "done $id ok=$($res[0]) $($res[1])"
            $script:lastJob = "{0}  {1}" -f (Get-Date -Format 'HH:mm'), $(if ($res[0]) { 'printed' } else { "FAILED: $($res[1])" })
            Save-Status $true $pstate
            $body = @{ ok = $res[0]; msg = $res[1] } | ConvertTo-Json -Compress
            Invoke-WebRequest -UseBasicParsing -Method Post -Uri "$($Cfg.url)/api/done/$id" -Headers $headers `
                -ContentType 'application/json' -Body $body -TimeoutSec 30 | Out-Null
        }
    } catch {
        Log "error: $($_.Exception.Message)"
        $script:lastErr = $_.Exception.Message
        Save-Status $false $pstate
        Start-Sleep -Seconds $backoff
        $backoff = [Math]::Min($backoff * 2, 30)
    }
}
