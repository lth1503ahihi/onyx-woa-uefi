# Onyx OTG: verified state after R10

## Observations

- R10: PIL and proxy protocols both Not Found.
- SimpleFS count 12; two volumes contain readable `image/adsp.mdt`,
  `image/adsp_dtb.mdt` and their `.b00` headers.
- ADSP load span 0x4080000; DTB span 0x2644c. Both fit the respective
  configured reserved regions. Header agreement is not signature validation.
- The encompassing UEFI memory descriptor is reserved (type 0), from
  0x88100000 to 0x9df00000.
- R9: APSS/ADSP SMEM partition exists; only items 478 (descriptor) and 479
  (APSS transmit FIFO) were found. Item 480 was absent, and four FIFO indices
  remained zero. This demonstrates no established GLINK exchange, not proof
  of the processor's reset state.
- R8: EL1 stage-1 translation succeeds for channel status at 0x0c7ba008.
  The last screen line is immediately before the MMIO read, with no following
  status or exception text. Cause remains unresolved; a mapped address alone
  does not establish hardware access or clocks.
- OrangeFox independently maps S7:0x2750 to 0x0c7ba000..0x0c7bafff.

## Known-working Android reference

Logs: `out/onyx_otg_regs_r7.log`, `out/onyx_dsp_regs.log`.
Mouse enumerated as YSPRINGTECH USB OPTICAL MOUSE, VID/PID 10c4:0005.
Phone reported source/host with approximately 5085 mV.

| Register | PC / detached | OTG stable |
|---|---|---|
| SC8581 0x0b | 0x38 | 0x38 |
| SC8581 0x0e | 0x01 | 0x05 |
| PMIC 0x2740 | 0xc3 | 0xc3 |
| PMIC 0x2750 | 0x00 | 0x01 |
| PMIC 0x2753 | 0x33 | 0x33 (transient 0x35) |

These are observations, not a complete safe initialization sequence.
Do not apply legacy SMB5 CMD_OTG=0x2740 as established fact on this chip.
SC8581 CHG_EN and QB_EN remain clear in 0x38; reverse mode alone does not
establish that SC8581 is producing VBUS.

R7 proves GPIO126 high followed by 400 ms makes I2C address 0x6f respond
with SC8581 ID 0x81. TLMM GPIO36/37 bit-banged open-drain I2C worked.
The routine restored the pin configuration and NLPM low afterward.

## Original Onyx loader available locally

`/tmp/onyx_fv2_drivers/PILDxe/PILDxe.efi` (122880 bytes)
`/tmp/onyx_fv2_drivers/PILProxyDxe/PILProxyDxe.efi` (40960 bytes)

PIL GUID: `1f4f1da3-4d8d-4894-ba2a-13d3207f9739`.
ADSP proxy GUID: `36fe27e1-33e9-45ad-98da-c88438ca8816`.
Stock QcomChargerDxeLA calls PIL vtable +8 with UTF-16 `FULL_ADSP`.
That is an observed call site, not a fully audited protocol declaration.

`extracted/xbl_config_fdt.txt`:
- FULL_ADSP_DTB: PAS 36, base 0x9a280000, limit 0x80000.
- FULL_ADSP: PAS 1, base 0x9a300000, limit 0x4080000.
- Preimage FULL_ADSP_DTB, proxy GUID above.
- Proxy votes require `/vcs/vdd_lpi_mx`, `/vcs/vdd_lpi_cx`,
  and `/icb/arbiter`.
- AutoStartImages empty. RetailImages lists only ABL, SPSS, ImageFv.
  Need determine whether platform retail gating affects FULL_ADSP.
- PILProxy strings explicitly include failed regulator/ICB votes and an
  SSR callback dependency.

## Next engineering work

Audit loader entry, platform retail gating, proxy resource readiness, SSR,
SCM and metadata validation before invoking PIL. Successful registration of
PIL alone does not supply ADSP power, interconnect or firmware authentication.
Do not replace required votes with success stubs or bypass firmware checks.
Keep VcsDxe and ICBDxe out of FV as requested.

No R11 has been built or booted. Current source/image remains R10.
All phone tests so far used RAM-only fastboot boot; no Android partitions
were flashed. Always set slot a before boot.

## Logging caveat

ADSP ulog captured buffered PC-connected messages but did not continuously
capture the OTG interval. Do not describe those logs as an observed ADSP OTG
command sequence. The register snapshots did capture stable OTG.
The temporary debugfs mount was unmounted and ulog enable restored to 0,
time_ms to 1000 before returning to UEFI.
