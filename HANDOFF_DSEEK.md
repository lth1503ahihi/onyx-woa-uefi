# Handoff to dseek harness

## LIVE UPDATE: backup launched after handoff request

### FINAL BACKUP RESULT: COMPLETE AND VERIFIED

`out/backup-current-20261216-023138/manifest.json` records COMPLETE_VERIFIED.
- `esp.img.zst`: 11266374 compressed bytes; 536870912 raw bytes verified.
- `win.img.zst`: 7750794879 compressed bytes; 98670981120 raw bytes verified.
- `gpt-head.bin` and `gpt-tail.bin` also captured.
- Both compressed streams decompressed successfully with full expected lengths.
- Compressed SHA256 values are in manifest.json.
- Phone partitions were read, not written. Last known phone state: recovery.
- These are compressed RAW images, NOT Android sparse images. Decompress before
  using a raw-image restoration workflow. Recreate/verify partition sizes and
  layout after AOSP installation; never blindly restore an old GPT.

Earlier incomplete/not-run notes below are superseded by this final result.

User requested backup again. `backup_current_onyx.py` has now been launched
via WSL Python. First attempt stopped at GPT capture due to dd diagnostic
output mixed into binary stdout; fixed by suppressing remote dd diagnostics.
Current background shell ID: `sh_27e685c4d001j25m2KgzIq4t0i`.
Directory: `out/backup-current-20261216-023138`.
ESP copied and verified: 536870912 raw bytes, 11266374 compressed bytes.
Windows copy has STARTED: 98670981120 raw bytes. Not yet confirmed complete.
Do NOT start another backup or change USB mode while it runs.
Completion is NOT yet established. Check timestamped `out/backup-current-*`
manifest for `COMPLETE_VERIFIED` and both partition verification flags.
Script now also captures GPT head/tail and verifies decompressed image lengths
and zstd integrity, without writing to phone partitions.
The older "not run" notes below describe the state before this update.

## Immediate priority: back up current Windows before user flashes AOSP

User explicitly requested handoff. Stop automatic phone operations until the
receiving agent coordinates with the user. No AOSP flash has been performed by
this agent.

**CURRENT WINDOWS HAS NOT BEEN BACKED UP. DO NOT SAY BACKUP IS COMPLETE.**

- Serial: `e623e3d4`.
- Last confirmed device state: **ADB recovery**, not fastboot.
- Last action changing device state: `fastboot -s e623e3d4 reboot recovery`.
- Recovery resolves `win` -> `/dev/block/sda36`, `esp` -> `/dev/block/sda35`.
- Neither Windows nor ESP appeared in `/proc/mounts`.
- Recovery has `/sbin/zstd`, `/system/bin/gzip`, but no ntfsclone found.
- PC C: free space was 16.52 GiB via PowerShell; WSL reported 36 GiB.
  Recheck actual free space rather than relying on either old value.
- Win partition size from fastboot: `0x16F93FB000`; ESP: `0x20000000`.
- User was about to install AOSP and expects `win`/`esp` to be lost.
  User has NOT yet flashed at last explicit report.

### Prepared but NOT run

`C:\Users\Administrator\AppData\Local\Temp\opencode\backup_current_onyx.py`

This script streams read-only raw ESP then win through recovery zstd to a
timestamped project `out/backup-current-*` folder, records compressed SHA256
and source sizes, and stops if host free space drops below 1 GiB.
It has NOT been executed or tested. It does not verify decompression itself
and it does not back up GPT. Review command quoting, shell pipefail/zstd support,
space requirements and verification before relying on it.

Existing `out/win.simg` is an OLD clean restore, NOT current Windows.
Existing ESP images and `out/gpt_sda_backup.bin` are historical; retain them.
Back up current GPT/layout too if repartitioning is expected, without restoring
GPT blindly over a later Android layout.

## Working baseline to preserve

- Redmi Turbo 4 Pro / xiaomi-onyx, SM8735 (Tuna).
- Windows boots to desktop; 8 logical CPUs confirmed by user.
- Powered OTG mouse works. GPU is BasicDisplay/software, not native Adreno.
- UFS Gear 5 stalls; Gear 4 is the established working restriction.
- Current UEFI:
  `out/xiaomi-onyx-woa-host-gear4-test.img`
  SHA256 `e8fcafca267849cd6992e4f4fa10574dd07460309345ed90e098656fc0417c82`.
- Current ESP: `out/esp_8core_bcd_test.img`, default 8-core with 4-core fallback.
- Eight cores needed BCD numproc restriction removed, not a new MADT/PPTT.
- Native local `Admin`, blank password; AutoLogon disabled.
- Login repair was initializing WORKGROUP with NetJoinDomain; not SAM reset.
- UFS registry under ControlSet001\Enum\ACPI\QCOM24A5\0\Device Parameters:
  HighSpeedGearMode=4, D3IdleTimeoutInMS=0x7fffffff,
  HPBFeatureToggle=0, WriteBoosterFeatureToggle=0.
- Touch/audio/Wi-Fi/native VBUS/display safe area/rotation still incomplete.

## Safety and workflow

- Do not flash Android boot/system/firmware or sda1..sda33/sdb..sdf.
- Only RAM-boot UEFI; esp/win writes need a justified coordinated step.
- Immediately before every fastboot boot:
  `fastboot -s e623e3d4 set_active a`.
- Do not overwrite working Windows with old win.simg without user agreement.
- No driver-ID forcing, Utilman replacement, further account-reset experiments.
- No publication/push authorized; stable and complete before release.
- Backups contain private hives/account data: do not publish.
- User prefers concise Vietnamese and is frustrated by delays/speculation.
- No subagents unless user/instructions explicitly request them.

## GPU/source research

Hardware: Adreno 825 / Gen8, chip ID 0x44030000, MMIO 0x03D00000.

1. User source:
   https://github.com/lth1503ahihi/konoha-kernel-gki
   main commit d6b71af752d00499a238ceff5bab30592cc8d0a8, kernel 6.6.143.
   Has Tuna gpucc/gcc/dispcc/pinctrl/interconnect.
   No KGSL/adreno_gen8/ICNSS/WCN7750 paths.
   `docs/KERNEL_SOURCE_REVIEW.md` records findings.
2. Official source supplied next:
   https://github.com/MiCode/Xiaomi_Kernel_OpenSource/tree/onyx-v-oss
   commit 58e48d87fdc02f1e2978547f75ea524962217cc5.
   PC-only partial clone:
   `C:\Users\Administrator\AppData\Local\Temp\opencode\micode-onyx-v-reference`.
   Complete tree listed: 78,168 files. Inspection still incomplete.
   `build.config.msm.onyx` inherits `msm-kernel/build.config.msm.sun`.
   `onyx.bzl` imports sun.bzl and xiaomi_sm8750_common.bzl.
   Do not infer hardware identity from shared build config.
3. Matching device tree branch VERIFIED TO EXIST, not yet cloned:
   https://github.com/MiCode/kernel_devicetree/tree/onyx-v-oss
   commit 2e51db4a1ea216ef69122485bf53161743da55b7.
   Next useful source to inspect.
4. Vendor graphics modules/Gen8 KGSL remain to locate.

Windows reference repositories:
- WOA-Project/windows_silicon_qcom_kailua (8 Gen 2).
- WOA-Project/windows_silicon_qcom_lanai (8 Gen 3).
- Project-Aloha/mu_aloha_platforms (existing UEFI basis).
- kevinshroff/oneplus-open-windows was suggested as GPU reference in earlier
  conversation; independently verify code/completeness/claims before trusting.

Official Qualcomm GPU 2026.10.1 downloaded and extracted AS DATA ONLY:
`C:\Users\Administrator\AppData\Local\Temp\opencode\gpu_2026_10_1`
Extracted qcdx8380 and qcdx8480 INF/SYS/CAT.
qcdx8480.inf: 32.0.181.0, 2026-10-06, X2 IDs QCOM0F36 / QCOM0FF5.
Catalog signature validated Microsoft Windows Hardware Compatibility Publisher.
**No Adreno 825 compatibility established; no driver/installer executed.**
Do not install wholesale laptop BSP or modify INF IDs as a compatibility fix.

## Other paths

Project:
`C:\Users\Administrator\.gemini\antigravity\scratch\onyx-woa-uefi`
WSL distro Ubuntu-24.04, repo `/root/mu_aloha_platforms`.
UEFI target `Platforms/TunaPkg/Device/xiaomi-onyx/`, silicon `Silicon/QC/Sm8735/`.
Android extracted DT `/tmp/vb.dts` in WSL (check existence).
Platform tools under project `tools/platform-tools/`.

Temp scripts:
- auto_ums.ps1 exports Windows READ-WRITE and reboots recovery: do NOT run
  blindly for a read-only backup.
- onyx_ums_standalone.sh supports `ro`/`rw`; exports ONLY sda36.
- auto_host_gear4_boot.ps1 MUST use `-KeepEsp`, otherwise restores 4-core ESP.
- inspect_konoha_reference.py accepts a repo path, lists matching tree names.

`HANDOFF_OPENCODE.md` predates several fixes and is stale.
Prefer this handoff plus current observations and docs/DAY3_DAY7_PLAN.md,
docs/WIFI_DRIVER_RESEARCH.md, docs/KERNEL_SOURCE_REVIEW.md.
