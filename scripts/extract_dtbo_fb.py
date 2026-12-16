#!/usr/bin/env python3
import re
import struct
from pathlib import Path
from extract_onyx_hw import parse_fdt, find_nodes, format_prop

ROM_IMAGES = Path("/mnt/c/Users/Administrator/Downloads/onyx_images_OS4.0.4.0.XOLCNXM_20261114.0000.00_17.0_cn_a7720b1b6c/onyx_images_OS4.0.4.0.XOLCNXM_17.0/images")
BASE_DIR = Path("/mnt/c/Users/Administrator/.gemini/antigravity/scratch/onyx-woa-uefi")
EXTRACTED = BASE_DIR / "extracted"
DOCS = BASE_DIR / "docs"


def parse_64bit_reg(val: bytes):
    """Parse pairs of 64-bit (base, size) from big-endian FDT reg property."""
    words = struct.unpack(f">{len(val)//4}I", val) if len(val) % 4 == 0 else ()
    pairs = []
    if len(words) >= 4 and len(words) % 4 == 0:
        for i in range(0, len(words), 4):
            base = (words[i] << 32) | words[i + 1]
            size = (words[i + 2] << 32) | words[i + 3]
            pairs.append((base, size))
    elif len(words) == 2:
        pairs.append((words[0], words[1]))
    return pairs


def extract_all_fdts(blob: bytes):
    fdts = []
    pos = 0
    while pos < len(blob):
        idx = blob.find(b"\xd0\x0d\xfe\xed", pos)
        if idx == -1:
            break
        try:
            tsz, root = parse_fdt(blob[idx:])
            if 40 < tsz <= len(blob) - idx and root is not None:
                fdts.append((idx, tsz, root))
                pos = idx + tsz
                continue
        except Exception:
            pass
        pos = idx + 4
    return fdts


def main():
    # 1. Parse vendor_boot.dtb reserved-memory
    vb_dtb = (EXTRACTED / "vendor_boot.dtb").read_bytes()
    vb_fdts = extract_all_fdts(vb_dtb)

    mem_lines = ["=== VENDOR_BOOT DTB #0 RESERVED-MEMORY ==="]
    splash_info = []
    if vb_fdts:
        _, _, root0 = vb_fdts[0]
        resv_nodes = find_nodes(root0, lambda p, n: p.startswith("/reserved-memory/") and p.count("/") == 2)
        for path, node in resv_nodes:
            name = node["name"]
            reg = node["props"].get("reg")
            alloc = node["props"].get("alloc-ranges")
            size_prop = node["props"].get("size")
            line = f"{name:40s}"
            if reg:
                pairs = parse_64bit_reg(reg)
                line += " reg=" + ", ".join(f"(0x{b:08x}, 0x{s:08x} [{s/1048576:.2f} MiB])" for b, s in pairs)
            if alloc:
                pairs = parse_64bit_reg(alloc)
                line += " alloc=" + ", ".join(f"(0x{b:08x}, 0x{s:08x})" for b, s in pairs)
            if size_prop and len(size_prop) >= 8:
                sz = struct.unpack(">Q", size_prop[:8])[0]
                line += f" size=0x{sz:x} ({sz/1048576:.2f} MiB)"
            mem_lines.append(line)
            if "splash" in name.lower() or "disp" in name.lower() or "fb" in name.lower():
                splash_info.append(f"[vendor_boot] {line}")

    # 2. Parse dtbo.img for splash_region / cont_splash / o10u_42_02_0a_dsc_vid
    dtbo_raw = (ROM_IMAGES / "dtbo.img").read_bytes()
    dtbo_fdts = extract_all_fdts(dtbo_raw)
    mem_lines.append(f"\n=== DTBO.IMG ({len(dtbo_fdts)} FDT overlays) ===")

    panel_info = []
    for idx, (off, tsz, root) in enumerate(dtbo_fdts):
        # Search for splash/display/panel/reserved-memory nodes
        hits = find_nodes(root, lambda p, n: bool(re.search(r"(splash|cont_splash|o10u|dsi_.*dsc|framebuffer|reserved-memory)", n["name"], re.I)))
        for path, node in hits:
            if "splash" in node["name"].lower() or "framebuffer" in node["name"].lower():
                reg = node["props"].get("reg")
                szp = node["props"].get("size")
                extra = ""
                if reg:
                    pairs = parse_64bit_reg(reg)
                    extra += " reg=" + ", ".join(f"(0x{b:08x}, 0x{s:08x} [{s/1048576:.2f} MiB])" for b, s in pairs)
                if szp and len(szp) >= 8:
                    sz = struct.unpack(">Q", szp[:8])[0]
                    extra += f" size=0x{sz:x}"
                splash_info.append(f"[dtbo #{idx} @ {hex(off)}] {path}{extra}")
                mem_lines.append(f"[dtbo #{idx}] {path}{extra}")
            if "o10u_42_02_0a_dsc_vid" in node["name"]:
                panel_info.append(f"[dtbo #{idx}] {path}")
                for k in ("qcom,mdss-dsi-panel-width", "qcom,mdss-dsi-panel-height", "qcom,mdss-dsi-bpp", "qcom,mdss-dsi-panel-framerate"):
                    if k in node["props"]:
                        panel_info.append(f"  {format_prop(k, node['props'][k])}")

    (EXTRACTED / "onyx_memory_map.txt").write_text("\n".join(mem_lines), encoding="utf-8")

    print(f"DTBO overlays: {len(dtbo_fdts)}")
    print("=== SPLASH / FRAMEBUFFER ===")
    for s in splash_info[:25]:
        print(s)
    print("=== PANEL ===")
    for p in panel_info[:20]:
        print(p)

    # Append to docs/onyx_hardware_profile.md
    doc_path = DOCS / "onyx_hardware_profile.md"
    existing = doc_path.read_text(encoding="utf-8")
    marker = "## 4. Reserved Memory & Framebuffer (`splash_region`)"
    if marker in existing:
        existing = existing[:existing.index(marker)]
    addition = [
        marker,
        f"- Full table saved to `extracted/onyx_memory_map.txt` ({len(dtbo_fdts)} DTBO overlays scanned).",
        "",
        "### Splash / Framebuffer Hits:",
    ] + [f"- `{s}`" for s in splash_info[:15]] + [
        "",
        "### Panel `o10u_42_02_0a_dsc_vid`:",
    ] + [f"- `{p}`" for p in panel_info[:15]]
    doc_path.write_text(existing.rstrip() + "\n\n" + "\n".join(addition) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
