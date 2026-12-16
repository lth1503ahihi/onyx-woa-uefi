# Onyx Windows-on-ARM research archive

This repository is a source, tooling, probe driver, log and evidence snapshot of
the Xiaomi Onyx Windows-on-ARM bring-up work (December 2026).

## What is included

- UEFI/platform sources and build helpers present in this project tree.
- `gpu-bringup/onyx-gpu-probe`: research WDM probe driver v4, build/sign scripts,
  KDNET memory mailbox, and logs.
- UEFI boot images (small), extracted firmware/research notes, documentation,
  scripts, platform tools and register dumps/screenshots.
- Local debug automation scripts under `scripts/remote-debug/`.

## Large artifacts NOT in this repository

GitHub rejects files over 100 MB and recommends repositories under a few GiB.
The following generated/raw artifacts (about 61 GiB total) are therefore kept
only on the original machine and are excluded by `.gitignore`:

- `iso/Win11_25H2_Arm64_en-us.iso` (public Windows installer ISO)
- `out/win.img`, `out/win.simg` (raw/sparse working partition images)
- `out/backup-current-20261216-023138/` (verified compressed backup, ~7.2 GiB)
- `out/esp*.img` (512 MiB ESP test/backup images, generated from sources)

No GPU hardware acceleration / WDDM driver was achieved. The probe driver is
research-only; it exposes MMIO reads/writes and a KDNET mailbox. The last state
is a clean Windows-on-ARM boot with BasicDisplay only.
