# Wi-Fi driver selection: onyx / SM8735

## Working baseline (2026-12-16)

- User confirmed Windows desktop, powered USB OTG mouse and eight logical CPUs.
- Eight-core test only changed ESP BCD: removed `numproc=4` from default entry;
  retained a four-core fallback entry.
- Working RAM-boot image: `out/xiaomi-onyx-woa-host-gear4-test.img`.
- Current ESP: `out/esp_8core_bcd_test.img`.
- UFS `HighSpeedGearMode=4` is persisted in the live Windows device registry.
- Local Admin has an empty password; AutoLogon disabled.
- Login became usable after standard NetJoinDomain API initialized missing
  local WORKGROUP policy. Do not recreate accounts, reset SAM or rerun OOBE.

## Hardware evidence

Extracted Android DT `/tmp/vb.dts`:

- `remoteproc-wpss@97000000`, compatible `qcom,tuna-wpss-pas`.
- `firmware-name = "wcn7750/wpss.mdt"`.
- WPSS uses SMP2P/GLINK/SMEM and remote PID 13.
- A generic QRTR-MHI node also declares device ID `0x1107`; this alone does not
  establish that the actual WLAN is a PCIe WCN785x device.
- The onyx Android device tree also references
  `firmware/wlan/qca_cld/wcn7750/WCNSS_qcom_cfg.ini`:
  https://github.com/IRedDragonICY/android_device_xiaomi_onyx/blob/lineage-23.2/Android.bp

The currently used minimal host ACPI has CPU, UFS and generic USB host nodes,
not the required WLAN/WPSS platform devices.

## Inspected Windows ARM64 candidates

Source: WOA-Project/Qualcomm-Reference-Drivers, `8380_CRD/200.0.57.0`.
These packages were downloaded and extracted on the PC ONLY.
No package was installed on the PC or phone.

| Package | Declared hardware | Decision |
| --- | --- | --- |
| qcwlanmsl8380 | WCN6750, `WPSS\VEN_QCOM&DEV_0C28` | No proven WCN7750 match |
| qcwlanhmt8380 | WCN785x, `PCI\VEN_17CB&DEV_1107` | PCIe path; not evidence of a WCN7750 match |
| qcwlanhsp8380 | 6490 family, `PCI\VEN_17CB&DEV_1103` | Different hardware |
| qcwlanmsl_ext_wpss8380 | SC8380 PIL/PDSR/WPSS ACPI extension | Board-specific; do not apply wholesale |

All three SYS files have PE Machine `0xAA64` (ARM64).
All downloaded CAT files passed Get-AuthenticodeSignature validation with
Microsoft Windows Hardware Compatibility Publisher. Catalog trust does not
establish hardware compatibility.

The WPSS extension contains SC8380-specific reserved-memory addresses
(e.g. WPSS `0x8FA00000`) and firmware configuration. Do NOT install it blindly
or substitute its WCN6750 firmware for the onyx WCN7750 firmware.

Extracted files:
`C:\Users\Administrator\AppData\Local\Temp\opencode\wifi_candidate_8380_200.0.57.0\`

## Next work / current blocker

- No direct WCN7750 Windows driver match was established from these candidates.
- Native WLAN requires compatible driver/firmware support plus the WPSS power,
  reserved-memory, PIL, IPC/GLINK and ACPI dependencies. Adding a made-up device
  ID to force an unrelated INF is not a valid compatibility test.
- Keep working eight-core/OTG baseline unchanged during research.
- Temporary networking via a compatible USB adapter or another phone's USB
  tethering is separate from enabling the internal WLAN.
