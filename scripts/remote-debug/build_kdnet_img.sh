#!/bin/bash
set -eo pipefail
cd /root/mu_aloha_platforms
source /root/mu_venv/bin/activate
D=Platforms/AndromedaPkg/Library/DeviceBootManagerLib/DeviceBootManagerLib.c
A=Platforms/TunaPkg/Device/xiaomi-onyx/ACPI
INC=Platforms/TunaPkg/Include/ACPI.inc
cp "$D" /root/DeviceBootManagerLib.c.bak_pre_kdnet
cp "$A/DSDT.aml" /root/DSDT_pre_kdnet.aml
cp "$INC" /root/ACPI.inc.pre_kdnet
python3 - <<'PY'
from pathlib import Path
base=Path('/root/mu_aloha_platforms')
# DSDT with URS0 (QCOM0D8B, _CID PNP0CA1/QCOMFFE1) + UFS0 + CPUs
acpi=base/'Platforms/TunaPkg/Device/xiaomi-onyx/ACPI'
(acpi/'DSDT.aml').write_bytes((acpi/'DSDT.aml.bak_with_ufs_usb').read_bytes())
# DBG2 fixed checksum copy from 8550 builtin
dbg=bytearray((base/'Platforms/SurfaceDuoACPI/8550/builtin/DBG2.aml').read_bytes())
dbg[9]=0
dbg[9]=(-sum(dbg))&0xFF
(acpi/'DBG2.aml').write_bytes(dbg)
print('DBG2 len',len(dbg),'sum',sum(dbg)%256,'cksum',hex(dbg[9]))
# ACPI.inc
inc=base/'Platforms/TunaPkg/Include/ACPI.inc'
s='''FILE FREEFORM = 7E374E25-8E01-4FEE-87F2-390C23C606CD {
    SECTION RAW = SurfaceDuoACPI/8550/builtin/APIC.aml
    SECTION RAW = SurfaceDuoACPI/8550/builtin/FACS.aml
    SECTION RAW = SurfaceDuoACPI/8550/builtin/FACP.aml
    SECTION RAW = TunaPkg/Device/$(TARGET_DEVICE)/ACPI/GTDT.aml
    SECTION RAW = TunaPkg/Device/$(TARGET_DEVICE)/ACPI/DBG2.aml
    SECTION RAW = TunaPkg/Device/$(TARGET_DEVICE)/ACPI/DSDT.aml
	SECTION UI = "AcpiTables"
}
'''
inc.write_text(s)
# DeviceBootManagerLib: no countdown, no DWC3 host init
p=base/'Platforms/AndromedaPkg/Library/DeviceBootManagerLib/DeviceBootManagerLib.c'
t=p.read_text()
start=t.index('          for (UINT32 WaitSec = 20;')
end=t.index('          if ((gST != NULL) && (gST->ConOut != NULL)) gST->ConOut->SetAttribute (gST->ConOut, EFI_LIGHTGRAY);', start)
t=t[:start]+t[end:]
assert 'UNPLUG USB CABLE' not in t
assert 'volatile UINT32 *Dctl' not in t
p.write_text(t)
PY
stuart_build -c Platforms/TunaPkg/PlatformBuildNoSb.py TOOL_CHAIN_TAG=CLANGPDB TARGET=RELEASE TARGET_DEVICE=xiaomi-onyx 2>&1 | tail -5
out=/mnt/c/Users/Administrator/.gemini/antigravity/scratch/onyx-woa-uefi/out/xiaomi-onyx-woa-kdnet.img
cp Build/TunaPkg/xiaomi-onyx.img "$out"
cp /root/DeviceBootManagerLib.c.bak_pre_kdnet "$D"
cp /root/DSDT_pre_kdnet.aml "$A/DSDT.aml"
cp /root/ACPI.inc.pre_kdnet "$INC"
python3 - "$out" <<'PY'
import sys,zlib,lzma,re,hashlib
from pathlib import Path
b=zlib.decompress(Path(sys.argv[1]).read_bytes()[4096:],31)
parts=[b]
for m in re.finditer(b'\x5d\x00\x00',b):
    try:
        d=lzma.LZMADecompressor(format=lzma.FORMAT_ALONE,memlimit=128<<20)
        u=d.decompress(b[m.start():],max_length=64<<20)
        if d.eof: parts.append(u)
    except lzma.LZMAError: pass
allb=b''.join(parts)
for im in ('DBG2','GTDT','DSDT','PPTT','APIC','FACP'):
    print(im, allb.count(im.encode()))
for sig in (b'DBG2',b'GTDT',b'DSDT',b'APIC',b'FACP'):
    for part in parts:
        for m in re.finditer(sig,part):
            i=m.start()
            if i+36<len(part) and part[i+16:i+24]==b'QCOMEDK2':
                ln=int.from_bytes(part[i+4:i+8],'little')
                if 50<ln<4000:
                    t=part[i:i+ln]
                    print(sig.decode(),'len',ln,'md5',hashlib.md5(t).hexdigest()[:8],'sum',sum(t)%256,'URS0',b'URS0' in t,'QCOM0D8B',b'QCOM0D8B' in t)
print('countdown', '[ONYX] UNPLUG USB CABLE'.encode('utf-16le') in allb, 'DWC3', '[DWC3] Before'.encode('utf-16le') in allb)
PY
