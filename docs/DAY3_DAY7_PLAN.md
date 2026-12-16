# Day 3 to day 7: user target and engineering gates

User milestone: today is day 3; aim to finish and publish on GitHub by day 7.
User explicitly requires STABLE BEFORE PUBLICATION. Do not publish an unstable
or incomplete trial to meet the date. If stability/completion is not reached,
report the missed target rather than lowering the release standard.
This is a target, not a guarantee that unsupported proprietary hardware can
be enabled within four days. Do not label an unfinished port complete.

## Keep the verified baseline

- Windows desktop, local Admin with empty password, AutoLogon disabled.
- WORKGROUP initialized through the standard Windows API.
- Eight logical CPUs confirmed by user in Task Manager.
- Powered USB OTG mouse confirmed working.
- UFS limited to Gear 4 in the live device registry.
- Working UEFI: `out/xiaomi-onyx-woa-host-gear4-test.img`.
- ESP: `out/esp_8core_bcd_test.img`, with four-core fallback.
- Native phone-supplied USB VBUS, touchscreen, native Wi-Fi, GPU acceleration,
  audio and rounded-corner safe area are NOT established as working.

## Priority changed to GPU

Day 3–4 focus:
- Inspect official ARM64 graphics packages, particularly the X2/Gen8 branch.
- Match Adreno 825 chip ID `0x44030000`, firmware generation, and platform
  dependencies. An INF ID change is not evidence of actual GPU support.
- Check ACPI resources, GMU/power/clock/IOMMU and firmware requirements.
- Preserve BasicDisplay boot fallback before any native GPU binding.

If compatibility is disproven or remains unverified, report the exact blocker
immediately. Rebuilding UEFI or reinstalling Windows cannot manufacture a
missing proprietary kernel-mode GPU driver.

Remaining time:
- Work on other hardware only with a concrete compatible driver/platform path.
- Reserve time for reboot, storage, CPU-load and USB-input regression tests.
- Record supported, experimental and blocked features separately.

## Publication gate

- Complete the agreed feature scope and verify stability first. No experimental
  public release merely because the day-7 target has arrived.
- Require repeated clean boots, sustained CPU/storage workloads without hangs
  or data errors, reliable USB input, and functional hardware tests for the
  newly enabled GPU/network/audio features. Idle-only success is insufficient.
- Do not publish/push until user approves the actual result and repository.
- Publish source, reproducible build/deployment instructions, hardware matrix,
  safety/rollback instructions and limitations.
- Do not commit Windows images, ISO/WIM files, account hives, credentials or
  private logs. Review licensing before distributing proprietary drivers or
  vendor firmware; prefer original download links and extraction scripts.
- Never overwrite the working Windows installation or flash Android partitions.
