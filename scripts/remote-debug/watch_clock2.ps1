$ErrorActionPreference = 'Continue'
$base = 'C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi'
$fb = Join-Path $base 'tools\platform-tools\fastboot.exe'
$adb = Join-Path $base 'tools\platform-tools\adb.exe'
$out = Join-Path $base 'out\reinstall-20261216-current'
$log = Join-Path $out 'watch_clock2.txt'
"WATCH_START $(Get-Date -Format o)" | Set-Content -LiteralPath $log -Encoding ASCII
# Wait for automatic shutdown/reboot after clock2 probe to land in fastboot.
$deadline = (Get-Date).AddMinutes(60)
$found = $false
while ((Get-Date) -lt $deadline) {
    $o = (& $fb devices 2>&1 | Out-String)
    if ($o -match 'e623e3d4\s+fastboot') { $found = $true; break }
    Start-Sleep -Seconds 2
}
if (-not $found) { Add-Content $log 'TIMEOUT_WAITING_FASTBOOT'; exit 1 }
Add-Content $log ("FASTBOOT_DETECTED " + (Get-Date -Format o))
& $fb -s e623e3d4 set_active b 2>&1 | Out-Null
& $fb -s e623e3d4 reboot recovery 2>&1 | Out-Null
$adbUp = $false
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 1
    $a = (& $adb devices 2>&1 | Out-String)
    if ($a -match 'e623e3d4\s+recovery') { $adbUp = $true; break }
}
if (-not $adbUp) { Add-Content $log 'NO_RECOVERY_ADB'; exit 1 }
Add-Content $log ("RECOVERY_ADB " + (Get-Date -Format o))
# Schedule recovery to reboot back to bootloader in 75 seconds, before replacing ADB with UMS.
& $adb -s e623e3d4 shell "setsid sh -c 'sleep 75; reboot bootloader' >/dev/null 2>&1 </dev/null & echo REBOOT_SCHEDULED" 2>&1 | Out-Null
& $adb -s e623e3d4 push 'C:\Users\Administrator\AppData\Local\Temp\opencode\onyx_ums_standalone.sh' /tmp/onyx_ums_standalone.sh 2>&1 | Out-Null
& $adb -s e623e3d4 shell 'chmod 755 /tmp/onyx_ums_standalone.sh; setsid sh /tmp/onyx_ums_standalone.sh rw >/tmp/onyx_ums_run.log 2>&1 </dev/null & echo STARTED' 2>&1 | Out-Null
Start-Sleep -Seconds 5
$p = Get-Partition -DiskNumber 1 -PartitionNumber 1 -ErrorAction SilentlyContinue
if ($p) { try { $p | Set-Partition -NewDriveLetter W -ErrorAction Stop } catch { Add-Content $log ("ASSIGN_WARN " + $_.Exception.Message) } }
Start-Sleep -Seconds 1
if (Test-Path 'W:\') {
    foreach ($name in 'clock8.log','clock7.log','clock6.log','clock5.log','clock4.log','clock3.log','clock2.log','gpuprobe-info.txt','setup.log') {
        $src = Join-Path 'W:\OnyxGpuProbe' $name
        if (Test-Path $src) { Copy-Item $src (Join-Path $out $name) -Force; Add-Content $log ("COPIED " + $name + " " + (Get-Item (Join-Path $out $name)).Length) }
    }
    & "$env:SystemRoot\System32\mountvol.exe" 'W:' /p 2>&1 | Out-Null
    Add-Content $log 'W_RELEASED'
} else { Add-Content $log 'W_NOT_PRESENT' }
Add-Content $log ("AUTO_READ_DONE " + (Get-Date -Format o))
Write-Output 'AUTO_READ_DONE'
