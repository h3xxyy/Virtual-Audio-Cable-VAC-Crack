# restore.ps1 - undo crack.ps1: put original driver + control panel back,
# turn test signing off, remove the test certificate. Self-elevates via UAC.
# Optional: powershell -ExecutionPolicy Bypass -File restore.ps1 -NoPause

param([switch]$NoPause)

$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$logPath = Join-Path $scriptDir 'restore.log'

if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $arg = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
    if ($NoPause) { $arg += " -NoPause" }
    Start-Process -Wait powershell -Verb RunAs -ArgumentList $arg
    exit
}

$lines = New-Object System.Collections.Generic.List[string]
function Log($m) { $lines.Add([string]$m); Write-Host $m }
function Flush() { Set-Content -Path $logPath -Value $lines }

Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class RebootFileR {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool MoveFileEx(string existing, string newName, int flags);
}
'@

function ScheduleDeleteOnReboot($path) {
    try { [RebootFileR]::MoveFileEx($path, $null, 4) | Out-Null } catch { }
}
function TakeOwnership($path) {
    & takeown.exe /f $path 2>&1 | Out-Null
    & icacls.exe $path /grant '*S-1-5-32-544:(F)' 2>&1 | Out-Null
}

try {
    Log ("[{0}] VAC restore started" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))
    $drv = Join-Path $env:WINDIR 'System32\drivers\vrtaucbl.sys'
    $ctl = Join-Path $env:ProgramFiles 'Virtual Audio Cable\vcctlpan.exe'
    $backup = Join-Path $scriptDir 'backup'
    $drvBak = Join-Path $backup 'vrtaucbl.sys.orig'
    $ctlBak = Join-Path $backup 'vcctlpan.exe.orig'
    $certSubject = 'CN=VAC 4.71 Test Signing'

    if (-not (Test-Path $ctlBak)) { throw "Backup missing: $ctlBak" }
    if (-not (Test-Path $drvBak)) { throw "Backup missing: $drvBak (reinstall VAC 4.71 to restore the driver)" }

    Get-Process vcctlpan -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 400
    Copy-Item $ctlBak $ctl -Force
    Log "[+] restored original vcctlpan.exe"

    TakeOwnership $drv
    try {
        Copy-Item $drvBak $drv -Force -ErrorAction Stop
    } catch {
        Log "[*] driver is loaded; swapping image on disk"
        $old = "$drv.old"
        if (Test-Path $old) { Remove-Item $old -Force -ErrorAction SilentlyContinue }
        Rename-Item $drv $old -Force -ErrorAction Stop
        Copy-Item $drvBak $drv -Force -ErrorAction Stop
        ScheduleDeleteOnReboot $old
    }
    Log "[+] restored original vrtaucbl.sys"

    $o = (& bcdedit.exe /set testsigning off 2>&1 | Out-String).Trim()
    Log "[*] bcdedit /set testsigning off: $o"

    foreach ($store in 'My','Root','TrustedPublisher') {
        Get-ChildItem "Cert:\LocalMachine\$store" -ErrorAction SilentlyContinue |
            Where-Object { $_.Subject -eq $certSubject } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
    Log "[+] removed test certificate"

    Log "[+] DONE. Reboot to load the original driver and clear Test Mode."
} catch {
    Log ("[-] ERROR: " + $_.Exception.Message)
    Flush
    if (-not $NoPause) { Read-Host 'Press Enter to close' }
    exit 1
}

Flush
if ($NoPause) { exit 0 }
$ans = Read-Host 'Reboot now? [y/N]'
if ($ans -match '^(?i)y') {
    & shutdown.exe /r /t 5 /c "VAC restore - rebooting" | Out-Null
    Write-Host '[*] Rebooting in 5 seconds...'
    Start-Sleep -Seconds 7
    exit
}
Read-Host 'Press Enter to close'
