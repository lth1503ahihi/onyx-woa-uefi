$ErrorActionPreference = 'Stop'
$script:mbAddr = 'fffff800`c7b94680'
$script:outDir = 'C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi\out\reinstall-20261216-current'
$script:mbFile = Join-Path $script:outDir 'mb.bin'
$script:kdCmdFile = 'C:\Users\Administrator\AppData\Local\Temp\opencode\kd_cmds.txt'
$script:kdBreak = 'C:\Users\Administrator\AppData\Local\Temp\opencode\kd_send_break.ps1'
$script:bridge = '/mnt/c/Users/Administrator/AppData/Local/Temp/opencode/kd_bridge_cf.py'
$script:mbSize = 4144

function Stop-KdProcess {
    Get-Process -Name kd -ErrorAction SilentlyContinue | Stop-Process -Force
    Start-Sleep -Milliseconds 300
}

function Start-KdBatch([string]$cmdText, [int]$settleMs = 2600) {
    Stop-KdProcess
    Set-Content -LiteralPath $script:kdCmdFile -Value $cmdText -Encoding ASCII
    Start-Process -FilePath 'wsl.exe' -ArgumentList @('-d','Ubuntu-24.04','-u','root','--','python3',$script:bridge) -WindowStyle Hidden | Out-Null
    Start-Sleep -Milliseconds $settleMs
    Copy-Item -LiteralPath $script:kdCmdFile -Destination (Join-Path $script:outDir 'kd_last_cmds.txt') -Force -ErrorAction SilentlyContinue
    $batchname = 'kd_batch_{0:HHmmssfff}.log' -f (Get-Date)
    & wsl.exe -d Ubuntu-24.04 -u root -- cp /tmp/kd_session3.log "/mnt/c/Users/Administrator/.gemini/antigravity/scratch/onyx-woa-uefi/out/reinstall-20261216-current/$batchname" 2>$null
}

function Send-KdBreak {
    $p = Get-Process -Name kd -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $p) { throw 'No kd.exe process to break' }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $script:kdBreak -DebuggerPid $p.Id | Out-Null
    Start-Sleep -Seconds 2
}

function Read-Mailbox {
    Stop-KdProcess
    Remove-Item -LiteralPath $script:mbFile -ErrorAction SilentlyContinue
    Start-KdBatch ".echo === MB_DUMP ===`r`n.writemem $($script:mbFile) $($script:mbAddr) L$($script:mbSize)`r`n" 2600
    $deadline = (Get-Date).AddSeconds(30)
    while (-not (Test-Path -LiteralPath $script:mbFile) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 200 }
    if (-not (Test-Path -LiteralPath $script:mbFile)) { throw 'writemem produced no mb.bin' }
    $b = $null
    for ($try = 0; $try -lt 50; $try++) {
        try { $b = [IO.File]::ReadAllBytes($script:mbFile); break } catch { Start-Sleep -Milliseconds 200 }
    }
    if ($null -eq $b) { throw 'mailbox dump stayed locked' }
    if ($b.Length -lt $script:mbSize) { throw "bad mailbox dump length $($b.Length)" }
    $vals = New-Object 'UInt32[]' 1024
    $count = [BitConverter]::ToUInt32($b, 16)
    if ($count -gt 1024) { $count = 1024 }
    for ($i=0; $i -lt $count; $i++) { $vals[$i] = [BitConverter]::ToUInt32($b, 32 + ($i*4)) }
    $m = [pscustomobject]@{
        Seq = [BitConverter]::ToUInt32($b,0)
        Ack = [BitConverter]::ToUInt32($b,4)
        Op = [BitConverter]::ToUInt32($b,8)
        Status = [BitConverter]::ToUInt32($b,12)
        Count = [BitConverter]::ToUInt32($b,16)
        Value = [BitConverter]::ToUInt32($b,20)
        Address = [BitConverter]::ToUInt64($b,24)
        Values = $vals[0..([int]$count-1)]
    }
    $script:lastMailbox = $m
    return $m
}

function Initialize-TargetHalt {
    # Target is assumed running with an attached kd.exe. Halt it and leave it halted.
    Send-KdBreak
    Stop-KdProcess
}

function Invoke-MbRequest([uint32]$Op, [uint64]$Address, [uint32]$Count = 1, [uint32]$Value = 0) {
    $seq = [uint32](Get-Random -Minimum 100001 -Maximum 2000000000)
    $lo = [uint32]($Address -band 0xffffffff)
    $hi = [uint32](($Address -shr 32) -band 0xffffffff)
    $seqHex = '0x{0:x8}' -f $seq
    $opHex = '0x{0:x8}' -f $Op
    $countHex = '0x{0:x8}' -f $Count
    $valueHex = '0x{0:x8}' -f $Value
    $loHex = '0x{0:x8}' -f $lo
    $hiHex = '0x{0:x8}' -f $hi
    $cmds = ".echo === MB_REQ seq=$seq op=$Op addr=$('{0:x8}' -f [uint32]$Address) count=$Count value=$('{0:x8}' -f $Value) ===`r`ned $($script:mbAddr) $seqHex 0x00000000 $opHex 0x00000000 $countHex $valueHex $loHex $hiHex`r`ng"
    Start-KdBatch $cmds 2800
    Start-Sleep -Milliseconds 250
    Send-KdBreak
    Stop-KdProcess
    $m = Read-Mailbox
    $line = '{0:o} seq={1} ack={2} op={3} addr=0x{4:x8} count={5} value=0x{6:x8} status=0x{7:x8} vals=[{8}]' -f (Get-Date),$m.Seq,$m.Ack,$m.Op,$m.Address,$m.Count,$m.Value,$m.Status,(($m.Values | ForEach-Object { '0x{0:x8}' -f $_ }) -join ',')
    Add-Content -LiteralPath (Join-Path $script:outDir 'mailbox_transcript.txt') -Value $line -Encoding ASCII
    Write-Host $line
    if ($m.Seq -ne $seq -or $m.Ack -ne $seq) { throw "mailbox request not acknowledged (wanted seq=$seq got Seq=$($m.Seq) Ack=$($m.Ack))" }
    if ($m.Status -ne 0) { throw ("mailbox status 0x{0:x8}" -f $m.Status) }
    return $m
}

function Resume-Target {
    Start-KdBatch ".echo === RESUME_TARGET ===`r`ng" 2200
}
