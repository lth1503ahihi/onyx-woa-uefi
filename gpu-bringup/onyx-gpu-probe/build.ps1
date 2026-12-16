# Build onyx-gpu-probe.sys (ARM64 WDM) and gpuprobe.exe (ARM64 user mode)
# using MSVC Build Tools + WDK 10.0.26100. Run from PowerShell on the x64 host.
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$vs = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools'
$kit = 'C:\Program Files (x86)\Windows Kits\10'
$ver = '10.0.26100.0'
$vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvarsall.bat'
$out = Join-Path $here 'ARM64\Release'
New-Item -ItemType Directory -Force -Path $out | Out-Null
if (!(Test-Path $vcvars)) { throw "vcvarsall.bat not found: $vcvars" }
if (!(Test-Path (Join-Path $kit "Include\$ver\km\ntddk.h"))) { throw "WDK headers not found under $kit" }

$kmCl = "`"$vcvars`" amd64_arm64 >nul && cd /d `"$here`" && cl /nologo /c /kernel /W4 /O2 /Zi /D_ARM64_ /D_ARM64 /D_WIN64 /DUNICODE /D_UNICODE /I`"$kit\Include\$ver\km`" /I`"$kit\Include\$ver\km\crt`" /Fo`"$out\onyx-gpu-probe.obj`" /Fd`"$out\onyx-gpu-probe.pdb`" onyx-gpu-probe.c"
& cmd.exe /c $kmCl
if ($LASTEXITCODE -ne 0) { throw "KMD compile failed ($LASTEXITCODE)" }

$kmLink = "`"$vcvars`" amd64_arm64 >nul && link /nologo /DRIVER /SUBSYSTEM:NATIVE /ENTRY:GsDriverEntry /INTEGRITYCHECK /DEBUG /PDB:`"$out\onyx-gpu-probe.pdb`" /MAP:`"$out\onyx-gpu-probe.map`" /EXPORT:g_OnyxMailbox /OUT:`"$out\onyx-gpu-probe.sys`" /LIBPATH:`"$kit\Lib\$ver\km\arm64`" /LIBPATH:`"$kit\Lib\$ver\ucrt\arm64`" /LIBPATH:`"$kit\Lib\$ver\um\arm64`" `"$out\onyx-gpu-probe.obj`" ntoskrnl.lib BufferOverflowFastFailK.lib hal.lib wmilib.lib wdmsec.lib"
& cmd.exe /c $kmLink
if ($LASTEXITCODE -ne 0) { throw "KMD link failed ($LASTEXITCODE)" }

$umCl = "`"$vcvars`" amd64_arm64 >nul && cd /d `"$here`" && cl /nologo /O2 /W3 /utf-8 /DUNICODE /D_UNICODE gpuprobe.c /Fe:`"$out\gpuprobe.exe`" /Fo:`"$out\gpuprobe.obj`""
& cmd.exe /c $umCl
if ($LASTEXITCODE -ne 0) { throw "user-mode build failed ($LASTEXITCODE)" }

Get-ChildItem $out -File | Where-Object { $_.Extension -in '.sys','.exe' } | Select-Object Name, Length, LastWriteTime | Format-Table -AutoSize
