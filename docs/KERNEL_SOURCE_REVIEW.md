# Konoha GKI source review for SM8735 bring-up

User-provided source:
https://github.com/lth1503ahihi/konoha-kernel-gki

Inspected `main` at commit `d6b71af752d00499a238ceff5bab30592cc8d0a8`.
Makefile identifies kernel 6.6.143.

Reference clone (PC only, partial clone with no full checkout):
`C:\Users\Administrator\AppData\Local\Temp\opencode\konoha-gki-reference`

## Useful platform-specific source actually present

- `drivers/clk/qcom/gpucc-tuna.c`
- `drivers/clk/qcom/gcc-tuna.c`
- `drivers/clk/qcom/dispcc-tuna.c`
- `drivers/pinctrl/qcom/pinctrl-tuna.c`
- `drivers/interconnect/qcom/tuna.c`
- Corresponding Tuna clock bindings under `include/dt-bindings/clock/`.

`gpucc-tuna.c` was read directly. It documents:

- Lucid OLE GPU PLL configuration.
- GMU, hub, CX/GX and GPU SMMU clock branches.
- CX/GX power-domain control and relevant reset maps.
- Clocks explicitly retained as always enabled by the Linux probe.

These are useful hardware facts for matching existing extracted DT addresses
and implementing the Windows/UEFI-side platform initialization. They are NOT
a ready-made Windows GPU driver or a complete GPU startup sequence.

## Missing components at the inspected commit

The complete git tree (78,088 paths) contains no:

- `drivers/gpu/msm/` / KGSL.
- `adreno_gen8` implementation.
- ICNSS implementation or WCN7750-specific source paths.
- SM8735-named device tree files.

There are 237 files under the generic `drivers/gpu/drm/msm/`, but filenames
matching `gen8` in this tree belong to Intel i915, not Qualcomm Gen8.
The `sound/aoa/codecs/onyx.*` files are unrelated to this Xiaomi device.

Next source needed: matching Qualcomm/Xiaomi vendor modules, especially the
Gen8 KGSL/GMU implementation and device-specific DTS/DTBO source.

## Parallel Windows GPU inspection

Official Qualcomm package `2026.10.1` was downloaded and extracted as data.
No installer, SYS driver or bundled executable was run.

- `qcdx8480.inf`: version `32.0.181.0`, date 2026-10-06.
- Models include ACPI `QCOM0F36` / `QCOM0FF5` for X2-family devices.
- `qcdxkm8480.sys` and metadata were extracted for inspection.
- Catalog signature validated as Microsoft Windows Hardware Compatibility
  Publisher.
- No direct Adreno 825 compatibility has been established. Matching an INF ID
  or being ARM64/Gen8 is insufficient proof of compatibility.

## Safety and attribution

- Keep the working Windows/8-core/OTG/Gear-4 setup unchanged during source work.
- Do not flash an Android kernel or vendor partition.
- This Linux source is GPL-licensed; preserve attribution and review licensing
  before reusing code in a publicly distributed project. Hardware register
  documentation and an independently implemented Windows platform layer are
  distinct from copying an entire Linux driver.
