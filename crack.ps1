# crack.ps1 - one-click VAC 4.71 trial reminder removal (driver + control panel)
# Works on Virtual Audio Cable 4.71.0.14960 trial installed on Windows x64.
# Self-elevates via UAC. Run by double-clicking crack.bat.
# Optional: powershell -ExecutionPolicy Bypass -File crack.ps1 -NoPause
# (non-interactive: never prompts, never reboots).

param([switch]$NoPause)

$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$logPath   = Join-Path $scriptDir 'crack.log'

# ---------- self-elevate ----------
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
using System.IO;
using System.Text;

public static class VacPatch {
    static byte[] Hex(string s) {
        s = s.Replace(" ", "");
        byte[] b = new byte[s.Length / 2];
        for (int i = 0; i < b.Length; i++) b[i] = Convert.ToByte(s.Substring(i * 2, 2), 16);
        return b;
    }

    static bool Same(byte[] data, int off, byte[] exp) {
        if (off < 0 || off + exp.Length > data.Length) return false;
        for (int i = 0; i < exp.Length; i++) if (data[off + i] != exp[i]) return false;
        return true;
    }

    static byte[] U16(string s) {
        byte[] b = Encoding.Unicode.GetBytes(s);
        byte[] r = new byte[b.Length + 2];
        Buffer.BlockCopy(b, 0, r, 0, b.Length);
        return r;
    }

    static int CheckSumOffset(byte[] data) {
        int pe = BitConverter.ToInt32(data, 0x3C);
        int opt = pe + 24;
        if (BitConverter.ToUInt16(data, opt) != 0x20B) throw new Exception("not a PE32+ (x64) image");
        return opt + 64;
    }

    static void FixChecksum(byte[] data) {
        int coff = CheckSumOffset(data);
        Array.Clear(data, coff, 4);
        long total = 0;
        for (int i = 0; i < data.Length; i += 2) {
            int lo = data[i];
            int hi = (i + 1 < data.Length) ? data[i + 1] : 0;
            total += (lo | (hi << 8));
            total = (total & 0xFFFF) + (total >> 16);
        }
        total = (total & 0xFFFF) + (total >> 16);
        total = (total + data.Length) & 0xFFFFFFFF;
        Array.Copy(BitConverter.GetBytes((uint)total), 0, data, coff, 4);
    }

    static byte[] StripSignatureCopy(byte[] data) {
        int pe = BitConverter.ToInt32(data, 0x3C);
        int opt = pe + 24;
        int dd = opt + 0x70 + 4 * 8;
        uint certOff  = BitConverter.ToUInt32(data, dd);
        uint certSize = BitConverter.ToUInt32(data, dd + 4);
        if (certOff != 0 && certSize != 0 && (long)certOff + certSize == data.Length) {
            byte[] trimmed = new byte[certOff];
            Buffer.BlockCopy(data, 0, trimmed, 0, (int)certOff);
            Array.Clear(trimmed, dd, 8);
            return trimmed;
        }
        if (certOff != 0 || certSize != 0) {
            Array.Clear(data, dd, 8);
        }
        return data;
    }

    static readonly byte[] DRV_OLD1 = Hex("c6 81 20 02 00 00 01");
    static readonly byte[] DRV_NEW1 = Hex("90 90 90 90 90 90 90");
    static readonly byte[] DRV_OLD2 = Hex("44 29 b3 8c 0c 00 00");
    static readonly byte[] DRV_NEW2 = Hex("90 90 90 90 90 90 90");
    static readonly int DRV_OFF1 = 0x106F;
    static readonly int DRV_OFF2 = 0x7200;

    public static string DriverState(string path) {
        byte[] d = File.ReadAllBytes(path);
        bool orig = Same(d, DRV_OFF1, DRV_OLD1) && Same(d, DRV_OFF2, DRV_OLD2);
        bool pat  = Same(d, DRV_OFF1, DRV_NEW1) && Same(d, DRV_OFF2, DRV_NEW2);
        if (orig) return "original";
        if (pat)  return "patched";
        return "unknown";
    }

    public static string PatchDriverToFile(string inPath, string outPath) {
        byte[] d = File.ReadAllBytes(inPath);
        bool orig = Same(d, DRV_OFF1, DRV_OLD1) && Same(d, DRV_OFF2, DRV_OLD2);
        bool pat  = Same(d, DRV_OFF1, DRV_NEW1) && Same(d, DRV_OFF2, DRV_NEW2);
        if (!orig && !pat) throw new Exception("unexpected vrtaucbl.sys version (not VAC 4.71.0.14960)");
        if (orig) {
            Buffer.BlockCopy(DRV_NEW1, 0, d, DRV_OFF1, DRV_NEW1.Length);
            Buffer.BlockCopy(DRV_NEW2, 0, d, DRV_OFF2, DRV_NEW2.Length);
        }
        d = StripSignatureCopy(d);
        FixChecksum(d);
        File.WriteAllBytes(outPath, d);
        return orig ? "patched driver (flag write + countdown decrement NOPed)" : "driver already patched; signature stripped and checksum refreshed";
    }

    static readonly int LINE_TYPE = 0x15160;
    static readonly int LINE_TITLE = 0x19D80;
    static readonly int LINE_TIMER = 0x13658;

    public static string CtlPanState(string path) {
        byte[] d = File.ReadAllBytes(path);
        bool orig = Same(d, LINE_TYPE, U16("trial")) && Same(d, LINE_TITLE, U16("Virtual Audio Cable Control Panel (%s version)")) && Same(d, LINE_TIMER, U16("Silent for %u:%02u"));
        bool pat  = Same(d, LINE_TYPE, U16("cracked")) && Same(d, LINE_TITLE, U16("Virtual Audio Cable Control Panel (%s by h3xxy)")) && Same(d, LINE_TIMER, U16("xd lmao"));
        if (orig) return "original";
        if (pat)  return "patched";
        return "unknown";
    }

    static void PutSlot(byte[] d, int off, string oldS, string newS, int slot) {
        byte[] oldB = U16(oldS);
        if (!Same(d, off, oldB)) throw new Exception("unexpected ctlpan bytes at 0x" + off.ToString("X"));
        byte[] newB = U16(newS);
        if (newB.Length > slot) throw new Exception("new string does not fit slot at 0x" + off.ToString("X"));
        Array.Clear(d, off, slot);
        Buffer.BlockCopy(newB, 0, d, off, newB.Length);
    }

    public static string PatchCtlPanToFile(string inPath, string outPath) {
        byte[] d = File.ReadAllBytes(inPath);
        bool orig = Same(d, LINE_TYPE, U16("trial")) && Same(d, LINE_TITLE, U16("Virtual Audio Cable Control Panel (%s version)")) && Same(d, LINE_TIMER, U16("Silent for %u:%02u"));
        bool pat  = Same(d, LINE_TYPE, U16("cracked")) && Same(d, LINE_TITLE, U16("Virtual Audio Cable Control Panel (%s by h3xxy)")) && Same(d, LINE_TIMER, U16("xd lmao"));
        if (!orig && !pat) throw new Exception("unexpected vcctlpan.exe version (not VAC 4.71.0.14960)");
        if (orig) {
            PutSlot(d, LINE_TYPE,  "trial", "cracked", 16);
            PutSlot(d, LINE_TITLE, "Virtual Audio Cable Control Panel (%s version)", "Virtual Audio Cable Control Panel (%s by h3xxy)", 98);
            PutSlot(d, LINE_TIMER, "Silent for %u:%02u", "xd lmao", 38);
        }
        FixChecksum(d);
        File.WriteAllBytes(outPath, d);
        return orig ? "patched control panel (title + timer text)" : "control panel already patched; checksum refreshed";
    }
}
'@

Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class RebootFile {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern bool MoveFileEx(string existing, string newName, int flags);
}
'@

function ScheduleDeleteOnReboot($path) {
    try { [RebootFile]::MoveFileEx($path, $null, 4) | Out-Null } catch { }
}

function TakeOwnership($path) {
    & takeown.exe /f $path 2>&1 | Out-Null
    & icacls.exe $path /grant '*S-1-5-32-544:(F)' 2>&1 | Out-Null
}

try {
    $drv = Join-Path $env:WINDIR 'System32\drivers\vrtaucbl.sys'
    $ctl = Join-Path $env:ProgramFiles 'Virtual Audio Cable\vcctlpan.exe'
    $backup = Join-Path $scriptDir 'backup'
    $drvBak = Join-Path $backup 'vrtaucbl.sys.orig'
    $ctlBak = Join-Path $backup 'vcctlpan.exe.orig'
    $drvOut = Join-Path $scriptDir 'vrtaucbl_patched.sys'
    $ctlOut = Join-Path $scriptDir 'vcctlpan_patched.exe'
    $certSubject = 'CN=VAC 4.71 Test Signing'

    Log ("[{0}] VAC 4.71 crack started" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'))

    if (-not (Test-Path $drv) -or -not (Test-Path $ctl)) {
        throw "VAC 4.71 trial is not installed (missing vrtaucbl.sys or vcctlpan.exe)."
    }

    try { $sb = Confirm-SecureBootUEFI } catch { $sb = $false }
    Log "[*] Secure Boot: $sb"
    if ($sb) {
        throw "Secure Boot is ON. Test signing is ignored while Secure Boot is enabled. Disable Secure Boot in BIOS/UEFI and run again."
    }

    if (-not (Test-Path $backup)) { New-Item -ItemType Directory -Path $backup | Out-Null }

    # --- backup originals once ---
    $dState = [VacPatch]::DriverState($drv)
    if (-not (Test-Path $drvBak)) {
        if ($dState -eq 'original') {
            Copy-Item $drv $drvBak -Force
            Log "[+] backed up original vrtaucbl.sys -> backup\vrtaucbl.sys.orig"
        } elseif ($dState -eq 'patched') {
            Log "[!] installed driver already patched and no original backup exists (restore will need a VAC reinstall)"
        } else {
            throw "Installed vrtaucbl.sys is not the VAC 4.71.0.14960 build this crack supports."
        }
    } else { Log "[=] driver backup exists" }

    $cState = [VacPatch]::CtlPanState($ctl)
    if (-not (Test-Path $ctlBak)) {
        if ($cState -eq 'original') {
            Copy-Item $ctl $ctlBak -Force
            Log "[+] backed up original vcctlpan.exe -> backup\vcctlpan.exe.orig"
        } elseif ($cState -eq 'patched') {
            Log "[!] installed control panel already patched and no original backup exists"
        } else {
            throw "Installed vcctlpan.exe is not the VAC 4.71.0.14960 build this crack supports."
        }
    } else { Log "[=] control panel backup exists" }

    # --- patch from original backups ---
    $srcDrv = if (Test-Path $drvBak) { $drvBak } else { $drv }
    $srcCtl = if (Test-Path $ctlBak) { $ctlBak } else { $ctl }
    Log ("[+] " + [VacPatch]::PatchDriverToFile($srcDrv, $drvOut))
    Log ("[+] " + [VacPatch]::PatchCtlPanToFile($srcCtl, $ctlOut))

    # --- testsigning state ---
    $bcd = (& bcdedit.exe /enum '{current}' 2>&1 | Out-String)
    $tsOn = ($bcd -match '(?im)^\s*testsigning\s+Yes\s*$')
    Log "[*] testsigning currently: $(if ($tsOn) { 'ON' } else { 'OFF' })"

    # --- self-signed driver signing cert ---
    Get-ChildItem 'Cert:\LocalMachine\My' | Where-Object { $_.Subject -eq $certSubject } | Remove-Item -Force -ErrorAction SilentlyContinue
    foreach ($store in 'Root','TrustedPublisher') {
        Get-ChildItem "Cert:\LocalMachine\$store" | Where-Object { $_.Subject -eq $certSubject } | Remove-Item -Force -ErrorAction SilentlyContinue
    }
    $cert = New-SelfSignedCertificate -Type CodeSigningCert -Subject $certSubject -CertStoreLocation 'Cert:\LocalMachine\My' -NotAfter (Get-Date).AddYears(3) -KeyLength 2048 -HashAlgorithm SHA256
    $cer = Join-Path $scriptDir 'vac_crack.cer'
    Export-Certificate -Cert $cert -FilePath $cer -Force | Out-Null
    Import-Certificate -FilePath $cer -CertStoreLocation 'Cert:\LocalMachine\Root' | Out-Null
    Import-Certificate -FilePath $cer -CertStoreLocation 'Cert:\LocalMachine\TrustedPublisher' | Out-Null
    $sig = Set-AuthenticodeSignature -FilePath $drvOut -Certificate $cert -HashAlgorithm SHA256
    Log "[+] test certificate created: $($cert.Thumbprint)"
    Log "[+] signed patched driver: $($sig.Status)"
    if ($sig.Status -ne 'Valid') { throw "Driver signing failed: $($sig.Message)" }

    # --- install patched control panel ---
    Get-Process vcctlpan -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 400
    Copy-Item $ctlOut $ctl -Force
    Log "[+] installed patched vcctlpan.exe"

    # --- install patched driver ---
    TakeOwnership $drv
    $installed = $false
    try {
        Copy-Item $drvOut $drv -Force -ErrorAction Stop
        $installed = $true
    } catch {
        Log "[*] driver is loaded; swapping image on disk"
        $old = "$drv.old"
        if (Test-Path $old) { Remove-Item $old -Force -ErrorAction SilentlyContinue }
        Rename-Item $drv $old -Force -ErrorAction Stop
        Copy-Item $drvOut $drv -Force -ErrorAction Stop
        ScheduleDeleteOnReboot $old
        $installed = $true
    }
    if (-not $installed) { throw "Could not replace vrtaucbl.sys" }
    Log "[+] installed patched vrtaucbl.sys"

    $rebootNeeded = $false
    if (-not $tsOn) {
        $o = (& bcdedit.exe /set testsigning on 2>&1 | Out-String).Trim()
        Log "[*] bcdedit /set testsigning on: $o"
        $rebootNeeded = $true
    }

    if ($tsOn) {
        # testsigning is already active this boot: restart the device to load the new driver now.
        $svc = $null
        Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services' | ForEach-Object {
            $p = (Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue).ImagePath
            if ($p -and $p -match 'vrtaucbl\.sys') { $svc = $_.PSChildName }
        }
        if ($svc) {
            $inst = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$svc\Enum" -ErrorAction SilentlyContinue).'0'
            if ($inst) {
                $o = (& pnputil.exe /restart-device "$inst" 2>&1 | Out-String).Trim()
                Log "[*] pnputil /restart-device: $($o -replace "\r?\n", ' | ')"
                $q = (& sc.exe query $svc | Out-String)
                if ($q -match 'STATE\s+:\s+4') { Log "[+] driver reloaded and RUNNING (no reboot needed)" }
                else { Log "[!] driver did not reload cleanly; reboot required"; $rebootNeeded = $true }
            } else { $rebootNeeded = $true }
        } else { $rebootNeeded = $true }
    } else {
        Log "[!] testsigning was OFF; a reboot is required to load the signed driver"
    }

    if ($rebootNeeded) {
        Log "[+] DONE. Reboot to finish."
    } else {
        Log "[+] DONE. Crack is live now (Test Mode watermark will remain while test signing is ON)."
    }
} catch {
    Log ("[-] ERROR: " + $_.Exception.Message)
    Flush
    if (-not $NoPause) { Read-Host 'Press Enter to close' }
    exit 1
}

Flush

if ($NoPause) { exit 0 }

if ($rebootNeeded) {
    $ans = Read-Host 'Reboot now? [y/N]'
    if ($ans -match '^(?i)y') {
        & shutdown.exe /r /t 5 /c "VAC crack installed - rebooting" | Out-Null
        Write-Host '[*] Rebooting in 5 seconds...'
        Start-Sleep -Seconds 7
        exit
    }
}
Read-Host 'Press Enter to close'
