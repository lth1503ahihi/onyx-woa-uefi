# Deploy the research-only onyx-gpu-probe driver on ARM64 Windows.
# Run elevated (Administrator PowerShell) from the copied deploy folder.
# -EnableTestSigning only edits BCD and asks for a reboot; it does not load the driver.
param(
    [switch]$EnableTestSigning,
    [switch]$Uninstall,
    [switch]$SkipDriverStart,
    [string]$Source = $PSScriptRoot
)
$ErrorActionPreference = 'Stop'
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (!$isAdmin) { throw 'Run this script from an elevated PowerShell.' }

if ($Uninstall) {
    & sc.exe stop OnyxGpuProbe 2>$null | Out-Null
    & sc.exe delete OnyxGpuProbe 2>$null | Out-Null
    Remove-Item 'C:\Windows\System32\drivers\onyx-gpu-probe.sys' -Force -ErrorAction SilentlyContinue
    Write-Host 'Service removed. Driver file deleted. Reboot to clear test signing if desired.'
    exit 0
}

if ($EnableTestSigning) {
    & bcdedit.exe /set testsigning on
    if ($LASTEXITCODE -ne 0) { throw 'bcdedit failed' }
    Write-Host 'Test signing enabled. Reboot Windows-on-onyx first, then run this script again without -EnableTestSigning.'
    exit 0
}

$state = (& bcdedit.exe /enum '{current}' | Out-String)
if ($state -notmatch '(?im)^testsigning\s+Yes\s*$') {
    throw 'Test signing is not active. Run: .\install-device.ps1 -EnableTestSigning ; reboot; then rerun without the switch.'
}

$sys = Join-Path $Source 'onyx-gpu-probe.sys'
$exe = Join-Path $Source 'gpuprobe.exe'
$cer = Join-Path $Source 'OnyxGpuProbeTestRoot.cer'
foreach ($f in $sys,$exe,$cer) { if (!(Test-Path $f)) { throw "Missing $f" } }

Import-Certificate -FilePath $cer -CertStoreLocation Cert:\LocalMachine\Root | Out-Null
Import-Certificate -FilePath $cer -CertStoreLocation Cert:\LocalMachine\TrustedPublisher | Out-Null
New-Item -ItemType Directory -Force -Path 'C:\OnyxGpuProbe' | Out-Null
Copy-Item $sys 'C:\Windows\System32\drivers\onyx-gpu-probe.sys' -Force
Copy-Item $exe 'C:\OnyxGpuProbe\gpuprobe.exe' -Force

& sc.exe query OnyxGpuProbe *> $null
if ($LASTEXITCODE -eq 0) {
    & sc.exe stop OnyxGpuProbe *> $null
    & sc.exe delete OnyxGpuProbe *> $null
    Start-Sleep -Milliseconds 500
}
& sc.exe create OnyxGpuProbe type= kernel start= demand binPath= '\SystemRoot\System32\drivers\onyx-gpu-probe.sys' DisplayName= 'Onyx GPU probe (research only)'
if ($LASTEXITCODE -ne 0) { throw 'sc create failed' }
if (!$SkipDriverStart) {
    & sc.exe start OnyxGpuProbe
    if ($LASTEXITCODE -ne 0) { throw 'sc start failed; check testsigning/Secure Boot and event log' }
    & 'C:\OnyxGpuProbe\gpuprobe.exe' info
}
