# One-shot mouse-only setup for onyx-gpu-probe, staged on the Windows partition
# and launched from the Startup folder on next logon. It self-elevates (UAC Yes).
$ErrorActionPreference = 'Continue'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$log = Join-Path $here 'setup.log'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    try {
        Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"' + $PSCommandPath + '"')) | Out-Null
    } catch {
        try { Set-Content -Path (Join-Path $here 'elevation_error.txt') -Value ($_ | Out-String) } catch {}
    }
    exit
}
try {
    Start-Transcript -Path $log -Force | Out-Null
    Write-Output ('START ' + (Get-Date -Format o) + ' user=' + $identity.Name)
    & (Join-Path $here 'install-device.ps1') -Source $here
    Write-Output ('INSTALL_EXIT=' + $LASTEXITCODE)
} catch {
    Write-Output ('ERROR: ' + ($_ | Out-String))
} finally {
    try { Stop-Transcript | Out-Null } catch {}
}
# Make the result readable from the PC on the next recovery boot.
try {
    & mountvol.exe S: /S | Out-Null
    New-Item -ItemType Directory -Force -Path 'S:\OnyxGpuProbe' | Out-Null
    Copy-Item -Path $log -Destination 'S:\OnyxGpuProbe\setup.log' -Force
    if (Test-Path (Join-Path $here 'gpuprobe-info.txt')) {
        Copy-Item -Path (Join-Path $here 'gpuprobe-info.txt') -Destination 'S:\OnyxGpuProbe\gpuprobe-info.txt' -Force
    }
} catch {
    try { Add-Content -Path $log -Value ('COPY_TO_ESP_ERROR: ' + ($_ | Out-String)) } catch {}
}
