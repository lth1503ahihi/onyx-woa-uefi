# Handoff: Windows 11 Pro 25H2 ARM64 on Xiaomi Redmi Turbo 4 Pro (`xiaomi-onyx`, SM8735)

## 1. Current Milestone (DONE & VERIFIED)
- **Windows 11 Pro 25H2 ARM64 setup (`specialize` + OOBE) is 100% COMPLETE.**
- Boots cleanly to **Winlogon (`Sign in` / `Onyx`) in 26 seconds on 4 cores** (`numproc 4`) using:
  - UEFI: `C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi\out\xiaomi-onyx-woa-gtdt-mmio.img`
  - ESP (flashed on `sda35`): `esp_4core_sysbcd.img` (`numproc 4`, `KeyName=BCD00000000`, `System=1`, `TreatAsSystem=1`)
  - Windows (`sda36`): clean 4Kn NTFS (`win.simg` already flashed & specialized; **no need to reflash `win.simg`**)
- **Note on Winlogon:** User sees `"The user name or password is incorrect"` because `AutoLogon` failed with empty password on `Onyx` — clicking `OK -> Sign in` enters Desktop, which is why we are bringing up **USB-C OTG Host Mode** first.

## 2. Environment & Safety Rules (STRICT)
- **Device serial:** `e623e3d4`
- **Platform tools:** `C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi\tools\platform-tools\fastboot.exe` and `adb.exe`
- **WSL build env:** Distro `Ubuntu-24.04`, user `root` (NOT default `crb`), venv `/root/mu_venv/bin/activate`, repo `/root/mu_aloha_platforms`
- **Incremental build (~25s):**
  ```bash
  stuart_build -c Platforms/TunaPkg/PlatformBuildNoSb.py TOOL_CHAIN_TAG=CLANGPDB TARGET=RELEASE TARGET_DEVICE=xiaomi-onyx
  ```
  Output: `/root/mu_aloha_platforms/Build/TunaPkg/xiaomi-onyx.img`
- **CRITICAL SAFETY RULES:**
  1. **NEVER** `fastboot flash` Android boot/system/firmware partitions (`sda1..sda33`, `sdb..sdf`). **ONLY** use `fastboot boot <uefi.img>` (RAM-only) for UEFI, and **ONLY** flash `esp` (`sda35`) or `win` (`sda36`).
  2. **Do NOT flash stock HyperOS ROM** (would wipe `win`). OrangeFox is installed on `recovery` (`adb` root access + read-only NTFS mount via `/system/bin/mount.ntfs -o ro /dev/block/sda36 /tmp/win`).
  3. **If `fastboot boot` fails with `Load Error`:** ABL marks `slot-unbootable:a: yes` after hard power-offs. Always run `fastboot -s e623e3d4 set_active a` before `fastboot boot`.
  4. **User backups:** `C:\Users\Administrator\Downloads\onyx_backup_20261215` and `C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi\out\gpt_sda_backup.bin`.
  5. **Language:** Respond concisely in **Vietnamese**. Remind user not to leave phone hot too long (hold Power ~10s).

## 3. Root-Cause Fixes Already Applied
1. **`GTDT.aml` (`Platforms/TunaPkg/Device/xiaomi-onyx/ACPI/GTDT.aml`):**
   - Full `8550/builtin/GTDT.aml` with `Platform Timer Count = 1` (`0x17420000`, frame `0x17421000`, EL0 `0x17422000`, IRQs `0x28`/`0x26` matching `extracted/vendor_boot.dtb`), checksum fixed to `0xD6`. This **completely eliminated** the `0x133 DPC_WATCHDOG_VIOLATION` and boot freezes.
2. **`GIC_V3_WITHOUT_IRM`:** Re-enabled (`PLATFORM_HAS_GIC_V3_WITHOUT_IRM_FLAG_SUPPORT_ERRATA == 1`) in `OsLoaderIntercepter.c`.
3. **Hardware registers verified on-device:**
   - `GICD_CTLR=0x080000D2`, `GICD_TYPER=0xF96B011F` (`No1N=0`, `ITLines=31`), `GICD_IIDR=0x47000070`
   - `GICR0=0x0000000000000001`, `GICR1=0x0000010000000101`, `GICR7=0x0000070000000711` (matches `APIC.aml` 100%)
   - `CNTFRQ=19200000`, `MPIDR=0x81000000`, `MIDR=0x410FD811`
   - `UFS CAP=0xD5C7031F`, `VER=0x00000400`, `HCS=0x0000010F` (`storufs.sys` + `QCOM24A5` working)
4. **`ExitBootServices` (`MU_BASECORE/MdeModulePkg/Core/Dxe/Event/Event.c`):** Skips only EBS callback `#15` (`EsrtFmpDxe`, harmless Qualcomm binary).
5. **BCD System Store (`out/esp_4core_sysbcd.img`):** Added `KeyName=BCD00000000`, `System=1`, `TreatAsSystem=1` under `BCD\Description`, fixing `spbcd.dll` `0xC0000098`.

## 4. Current State of USB-C OTG Host Bringup (IN PROGRESS)
- **`DSDT.aml`:** Added standalone `Device (USB0)` (`_HID "PNP0D15"`, `Memory32Fixed(0x0A600000, 0x00008000)`, `Interrupt(Level, ActiveHigh, Shared, 0x000000A5)`, `_CCA One`). Boots to Winlogon with zero BSOD, but mouse LED doesn't light up (no 5V VBUS / DWC3 still in Device Mode `GCTL=0x00102005`, `XHCI CAP=0x01200030`, `HCS1=0x02000340`, `STS=0`).
- **Extracted SM8735 FV2 drivers:** All 47 drivers from stock `uefi.elf` (offset `994056`) are at `/tmp/onyx_fv2_drivers/` in WSL.
- **Copied to `Platforms/TunaPkg/Device/xiaomi-onyx/Binaries/`:** `Qup`, `I2C`, `IPCCDxe`, `GlinkDxe`, `PmicGlinkDxe`, `UsbPwrCtrlDxe`, `UsbInitDxe`.
- **Patched `UsbConfigDxe`:** `PatchedBinaries/UsbConfigDxe/UsbConfigDxe.efi` has the 2 `HALIOMMU` branch patches (`0x3fe4: c80d00b5 -> 6e000014`, `0x4bf8: 28010034 -> 09000014`).
- **Late-load test results in `DeviceBootManagerLib.c`:**
  - `Qup`, `I2C`, `IPCCDxe`, `GlinkDxe`, `PmicGlinkDxe` all succeeded (`Fv=Success Load=Success -> Start... Success`).
  - `UsbPwrCtrlDxe` hung inside `StartImage`.
  - Skipping `UsbPwrCtrlDxe`: `UsbConfigDxe` also hung inside `StartImage`.
  - **Just built (ready to test if user boots it):** `out/xiaomi-onyx-woa-usb-vbus-halt4.img` skips `IPCC/Glink/PmicGlink/UsbPwrCtrl` (`Idx 3..6`) and tests `Qup + I2C + UsbConfig + UsbInit` (halted on screen for photo).
- **Clean backups to restore anytime:**
  - `/root/DeviceBootManagerLib.c.bak_gicinfo`
  - `/root/mu_aloha_platforms/Platforms/TunaPkg/Device/xiaomi-onyx/DXE.inc.bak_preusb`
  - `/root/mu_aloha_platforms/Platforms/TunaPkg/Device/xiaomi-onyx/APRIORI.inc.bak_preusb`
  - `/root/mu_aloha_platforms/Platforms/TunaPkg/Device/xiaomi-onyx/ACPI/DSDT.aml.bak_nousb`

## 5. Next Steps for OpenCode
1. **Finish USB-C OTG Host + 5V VBUS:**
   - Either debug why `UsbConfigDxe` / `UsbPwrCtrlDxe` hang in `StartImage` (e.g., missing `VcsDxe`/`ICBDxe`/`DTB` or `PMIC` GPIO/Type-C call), OR perform a proper clean Synopsys DWC3 + eUSB2 PHY host reset (`DCTL.CSFTRST` + `GCTL.CORESOFTRESET` + `PRTCAPDIR=1` + PMIC VBUS 5V boost) in `DeviceBootManagerLib.c`.
   - Once mouse works at Winlogon, click `OK -> Sign in` to enter **Desktop (`Onyx`)**.
2. **Enable 8 cores:** Switch `numproc 4` -> remove `numproc` (`esp_8core`) and add proper SM8735 `PPTT.aml`.
3. **Touchscreen driver:** Novatek `NVT-ts-spi` (`out/nvt_touch_info.txt`, `irq-gpio=590`, `19.2 MHz`).
4. **Audio & Adreno 825 GPU** (`qcom,adreno-gpu-gen8-6-0`, `chipid 0x44030000`, MMIO `0x3d00000`).

## UPDATE (USB host bringup status)
- Qualcomm UsbPwrCtrlDxe/UsbConfigDxe hang in StartImage even with CpuDeadLoop patched to ret (PatchedBinaries/UsbPwrCtrlDxe). Adding VcsDxe+ICBDxe overflows FVMAIN (99% full -> white screen). ABANDONED.
- Replaced with raw DWC3 host reset in DeviceBootManagerLib.c (DCTL.CSFTRST, GCTL.CORESOFTRESET + PHY resets, GCTL.PRTCAPDIR=1, xHCI HCRST). VERIFIED on device: GCTL 0x00102005 -> 0x00101005, CMD=0, STS=1(HCH), PORTSC1/2=0x200 (PP=1, no connect). Image: out/xiaomi-onyx-woa-dwc3-host-boot.img (no halt, 2s stall).
- PROBLEM: with that image + DSDT USB0 (PNP0D15) Windows reaches Winlogon then silently reboots after ~1 min. No BugCheck event in System.evtx, no Minidump (pulled via OrangeFox ro mount) -> looks like hard reset (SMMU fault / bus hang), not a BSOD. VBUS 5V still not provided (needs PMIC via ADSP glink, not available in UEFI) -> use a powered hub.
- NEXT: (1) boot host-mode init WITHOUT USB0 in DSDT (use xiaomi-onyx-woa-gtdt-mmio ACPI) to confirm Windows xHCI driver is the trigger; (2) if so, try DSDT USB0 without _CCA / with SMMU bypass, or keep Device mode; (3) 8-core test, touch (NVT SPI), audio, GPU.
- Do NOT add VcsDxe/ICBDxe to FV (size). Always fastboot set_active a before fastboot boot.
