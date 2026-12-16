# Redmi Turbo 4 Pro (`onyx`) — Extracted Hardware Profile

Extracted from Fastboot ROM `OS4.0.4.0.XOLCNXM` (Android 17 / HyperOS 4).

## 1. `vendor_boot.img` & Device Tree Summary
- Parsed **2** DTB blob(s) -> saved to `extracted/vendor_boot.dtb` and `extracted/vendor_boot_dt_summary.txt`.

### Key Hardware Nodes (from DTB #0):
- `/reserved-memory`
- `/soc/qcom,kgsl-3d0@3d00000`
  - `compatible = "qcom,adreno-gpu-gen8-6-0", "qcom,kgsl-3d0"`
  - `reg = <0x3d00000 0x40000 0x3d50000 0x10000 0x3d61000 0x3000 0x3d9e000 0x2000 0x10900000 0x80000 0x10048000 0x8000 0x10b05000 0x1000>`
  - `interrupts = <0x0 0x12c 0x4 0x0 0x50 0x4>`
  - `qcom,chipid = <0x44030000>`
- `/soc/interrupt-controller@17100000`
  - `compatible = "arm,gic-v3"`
  - `reg = <0x17100000 0x10000 0x17180000 0x200000>`
  - `interrupts = <0x1 0x9 0x4>`
- `/soc/timer@17420000`
  - `compatible = "arm,armv7-timer-mem"`
  - `reg = <0x17420000 0x1000>`
- `/soc/interrupt-controller@b220000`
  - `compatible = "qcom,tuna-pdc", "qcom,pdc"`
  - `reg = <0xb220000 0x10000 0x174000f0 0x64>`
- `/soc/ufshc_dma_resv_region`
- `/soc/ufshc@1d84000`
  - `compatible = "qcom,ufshc"`
  - `reg = <0x1d84000 0x3000 0x1d88000 0x18000 0x1da5000 0x2000 0x1da4000 0x10>`
  - `interrupts = <0x0 0x109 0x4>`
- `/soc/ssusb@a600000`
  - `compatible = "qcom,dwc-usb3-msm"`
  - `reg = <0xa600000 0x100000 0x1fc6000 0x4>`
- `/soc/ssusb@a600000/dwc3@a600000`
  - `compatible = "snps,dwc3"`
  - `reg = <0x0 0xa600000 0x0 0xd93c>`
  - `interrupts = <0x0 0x85 0x4>`
- `/soc/dwc3_mem_region`

## 2. `xbl_config.elf` Embedded FDTs
- Found **6** embedded FDT blob(s) -> saved to `extracted/xbl_config_fdt.txt`.

## 3. Qualcomm UEFI DXE Inventory
- `uefi.elf` decompressed FV: **4,296,712 bytes** (`extracted/uefi_fv.bin`), **58** `.dll` modules:
  - `ArmCpuDxe.dll`, `ArmGicDxe.dll`, `ArmTimerDxe.dll`, `CapsuleRuntimeDxe.dll`, `ChipInfo.dll`, `ClockDxe.dll`, `CmdDbDxe.dll`, `DALSys.dll`, `DALTLMM.dll`, `DevicePathDxe.dll`, `DiskIoDxe.dll`, `Ds28e30Dxe.dll`, `DxeCore.dll`, `EXCP.dll`, `EXFG.dll`, `Ebl.dll`, `EmbeddedMonotonicCounter.dll`, `EnglishDxe.dll`, `EnvDxeEnhanced.dll`, `Fat.dll`, `FvSimpleFileSystem.dll`, `HALIOMMU.dll`, `HSUART.dll`, `HWIODxeDriver.dll`, `HiiDatabase.dll`, `I2C.dll`, `ICBDxe.dll`, `MetronomeDxe.dll`, `NpaDxe.dll`, `OneWireDxe.dll`, `PartitionDxe.dll`, `PlatformInfoDxeDriver.dll`, `PmicDxe.dll`, `ProjectInfoDxe.dll`, `PwrUtilsDxe.dll`, `QcomBds.dll`, `QcomChargerApp.dll`, `QcomWDogDxe.dll`, `Qup.dll`, `RealTimeClock.dll`, `ResetRuntimeDxe.dll`, `RpmhDxe.dll`, `RscDxe.dll`, `RscRtDxe.dll`, `RuntimeDxe.dll`, `SCHandlerRtDxe.dll`, `SPMI.dll`, `ScmDxeCompat.dll`, `SecurityStubDxe.dll`, `ShmBridgeDxeLA.dll`, `SmemDxe.dll`, `TzDxeLA.dll`, `UFSDxe.dll`, `ULogDxe.dll`, `VariableDxe.dll`, `VcsDxe.dll`, `VerifiedBootDxe.dll`, `WatchdogTimer.dll`
- `imagefv.elf` decompressed FV: **6,156,296 bytes** (`extracted/imagefv_fv.bin`), **0** `.dll` modules:
- `imagefv.elf`: no LZMA FV `.dll` list found

## 4. Reserved Memory & Framebuffer (`splash_region`)
- Full table saved to `extracted/onyx_memory_map.txt` (1 DTBO overlays scanned).

### Splash / Framebuffer Hits:
- `[vendor_boot] non_secure_display_region                alloc=(0x00000000, 0xffffffff) size=0xc800000 (200.00 MiB)`
- `[dtbo #0 @ 0x40] /fragment@111/__overlay__/splash_region reg=(0xfc800000, 0x02b00000 [43.00 MiB])`

### Panel `o10u_42_02_0a_dsc_vid`:
- `[dtbo #0] /__local_fixups__/fragment@113/__overlay__/qcom,mdss_dsi_o10u_42_02_0a_dsc_vid`
- `[dtbo #0] /fragment@113/__overlay__/qcom,mdss_dsi_o10u_42_02_0a_dsc_vid`
- `  qcom,mdss-dsi-bpp = <0x1e>`
