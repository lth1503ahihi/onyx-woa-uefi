# Sign the test-only ARM64 driver with a local self-signed root + leaf cert.
# Run elevated on the build host now; later import root cert on the ARM64 device.
# Requirements on device: test signing enabled (bcdedit /set testsigning on).
param(
    [string]$Sys = (Join-Path $PSScriptRoot 'ARM64\Release\onyx-gpu-probe.sys'),
    [string]$RootSubject = 'CN=OnyxGpuProbeTestRoot',
    [string]$LeafSubject = 'CN=OnyxGpuProbeTest'
)
$ErrorActionPreference = 'Stop'
if (!(Test-Path $Sys)) { throw "Missing $Sys" }
$signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin" -Recurse -Filter signtool.exe -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -match '\\x64\\' } | Sort-Object FullName -Descending | Select-Object -First 1
if (!$signtool) { throw 'signtool.exe not found' }

$root = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq $RootSubject -and $_.HasPrivateKey } | Select-Object -First 1
if (!$root) {
    $root = New-SelfSignedCertificate -Type Custom -Subject $RootSubject -CertStoreLocation Cert:\LocalMachine\My -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 -KeyUsage CertSign,CRLSign,DigitalSignature -KeyExportPolicy Exportable -TextExtension @('2.5.29.19={text}CA=true&pathlength=0') -NotAfter (Get-Date).AddYears(3)
}
$rootCer = Join-Path $env:TEMP 'OnyxGpuProbeTestRoot.cer'
Export-Certificate -Cert $root -FilePath $rootCer -Force | Out-Null
Import-Certificate -FilePath $rootCer -CertStoreLocation Cert:\LocalMachine\Root | Out-Null
Import-Certificate -FilePath $rootCer -CertStoreLocation Cert:\LocalMachine\TrustedPublisher | Out-Null

# Remove the first self-signed leaf if present; use a leaf issued by our root.
Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq $LeafSubject -and $_.Issuer -eq $LeafSubject } | Remove-Item -ErrorAction SilentlyContinue
$leaf = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Subject -eq $LeafSubject -and $_.Issuer -eq $RootSubject -and $_.HasPrivateKey } | Select-Object -First 1
if (!$leaf) {
    $leaf = New-SelfSignedCertificate -Type CodeSigningCert -Subject $LeafSubject -Signer $root -CertStoreLocation Cert:\LocalMachine\My -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 -KeyUsage DigitalSignature -NotAfter (Get-Date).AddYears(2)
}

& $signtool.FullName sign /fd SHA256 /sm /sha1 $leaf.Thumbprint /v $Sys
if ($LASTEXITCODE -ne 0) { throw "signtool failed ($LASTEXITCODE)" }
$auth = Get-AuthenticodeSignature $Sys
if ($auth.Status -ne 'Valid') { throw "signature verify failed: $($auth.Status) $($auth.StatusMessage)" }
Write-Host "ROOT_CERT_FOR_DEVICE=$rootCer"
