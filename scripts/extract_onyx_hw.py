#!/usr/bin/env python3
import os
import re
import struct
import lzma
from pathlib import Path

ROM_IMAGES = Path("/mnt/c/Users/Administrator/Downloads/onyx_images_OS4.0.4.0.XOLCNXM_20261114.0000.00_17.0_cn_a7720b1b6c/onyx_images_OS4.0.4.0.XOLCNXM_17.0/images")
BASE_DIR = Path("/mnt/c/Users/Administrator/.gemini/antigravity/scratch/onyx-woa-uefi")
EXTRACTED = BASE_DIR / "extracted"
DOCS = BASE_DIR / "docs"
EXTRACTED.mkdir(parents=True, exist_ok=True)
DOCS.mkdir(parents=True, exist_ok=True)

FDT_MAGIC = 0xD00DFEED
FDT_BEGIN_NODE = 1
FDT_END_NODE = 2
FDT_PROP = 3
FDT_NOP = 4
FDT_END = 9


def align4(n: int) -> int:
    return (n + 3) & ~3


def parse_fdt(blob: bytes):
    if len(blob) < 40:
        raise ValueError("FDT too small")
    magic, totalsize, off_dt_struct, off_dt_strings, off_mem_rsvmap, version, last_comp_version, boot_cpuid_phys, size_dt_strings, size_dt_struct = struct.unpack(">10I", blob[:40])
    if magic != FDT_MAGIC:
        raise ValueError(f"Bad FDT magic: {hex(magic)}")

    strings = blob[off_dt_strings:off_dt_strings + size_dt_strings]
    struct_end = off_dt_struct + size_dt_struct

    def get_str(off: int) -> str:
        end = strings.find(b"\x00", off)
        if end == -1:
            end = len(strings)
        return strings[off:end].decode("utf-8", "replace")

    pos = off_dt_struct
    stack = []
    root = None

    while pos < struct_end and pos + 4 <= len(blob):
        token = struct.unpack(">I", blob[pos:pos + 4])[0]
        pos += 4
        if token == FDT_BEGIN_NODE:
            end = blob.find(b"\x00", pos)
            if end == -1:
                break
            name = blob[pos:end].decode("utf-8", "replace")
            pos = align4(end + 1)
            node = {"name": name or "/", "props": {}, "children": []}
            if stack:
                stack[-1]["children"].append(node)
            else:
                root = node
            stack.append(node)
        elif token == FDT_END_NODE:
            if stack:
                stack.pop()
        elif token == FDT_PROP:
            if pos + 8 > len(blob):
                break
            plen, nameoff = struct.unpack(">II", blob[pos:pos + 8])
            pos += 8
            val = blob[pos:pos + plen]
            pos = align4(pos + plen)
            if stack:
                stack[-1]["props"][get_str(nameoff)] = val
        elif token == FDT_NOP:
            continue
        elif token == FDT_END:
            break
        else:
            break

    return totalsize, root


def format_prop(name: str, val: bytes) -> str:
    if len(val) == 0:
        return f"{name} = <empty>"
    # Heuristic: printable null-terminated string(s)
    if val.endswith(b"\x00") and all(32 <= b < 127 or b == 0 for b in val):
        parts = [p.decode("ascii", "replace") for p in val[:-1].split(b"\x00")]
        if all(len(p) > 0 for p in parts):
            return f"{name} = " + ", ".join(f'"{p}"' for p in parts)
    if len(val) % 4 == 0 and len(val) <= 64:
        words = struct.unpack(f">{len(val)//4}I", val)
        return f"{name} = <" + " ".join(f"0x{w:x}" for w in words) + ">"
    return f"{name} = [{len(val)} bytes: {val[:32].hex()}...]"


def dump_fdt_text(node, indent=0, max_depth=10, lines=None):
    if lines is None:
        lines = []
    if node is None or indent > max_depth:
        return lines
    pad = "  " * indent
    lines.append(f"{pad}{node['name']} {{")
    for k, v in node["props"].items():
        lines.append(f"{pad}  {format_prop(k, v)}")
    for c in node["children"]:
        dump_fdt_text(c, indent + 1, max_depth, lines)
    lines.append(f"{pad}}};")
    return lines


def find_nodes(node, predicate, path="", out=None):
    if out is None:
        out = []
    if node is None:
        return out
    cur_path = path if node["name"] == "/" else f"{path}/{node['name']}"
    if predicate(cur_path, node):
        out.append((cur_path, node))
    for c in node["children"]:
        find_nodes(c, predicate, cur_path, out)
    return out


def extract_xbl_config():
    data = (ROM_IMAGES / "xbl_config.elf").read_bytes()
    out_lines = []
    pos = 0
    blob_idx = 0
    while True:
        idx = data.find(b"\xd0\x0d\xfe\xed", pos)
        if idx == -1:
            break
        try:
            totalsize, root = parse_fdt(data[idx:])
            if 40 < totalsize <= len(data) - idx and root is not None:
                blob_idx += 1
                out_lines.append(f"=== FDT #{blob_idx} at offset {hex(idx)}, size={totalsize} ===")
                dump_fdt_text(root, 0, 8, out_lines)
                out_lines.append("")
                pos = idx + totalsize
                continue
        except Exception:
            pass
        pos = idx + 4
    (EXTRACTED / "xbl_config_fdt.txt").write_text("\n".join(out_lines), encoding="utf-8")
    return blob_idx, out_lines


def extract_vendor_boot_dtb():
    raw = (ROM_IMAGES / "vendor_boot.img").read_bytes()
    magic = raw[:8]
    if magic != b"VNDRBOOT":
        raise RuntimeError(f"Unexpected vendor_boot magic: {magic}")
    ver, page_size, kernel_addr, ramdisk_addr, ramdisk_size = struct.unpack("<5I", raw[8:28])
    tags_addr, name_raw, hdr_size, dtb_size, dtb_addr = struct.unpack("<I16sIIQ", raw[2076:2112])

    def page_align(sz: int) -> int:
        return ((sz + page_size - 1) // page_size) * page_size

    dtb_offset = page_align(hdr_size) + page_align(ramdisk_size)
    dtb_blob = raw[dtb_offset:dtb_offset + dtb_size]
    (EXTRACTED / "vendor_boot.dtb").write_bytes(dtb_blob)

    # vendor_boot dtb may contain concatenated DTB blobs
    dtbs = []
    pos = 0
    while pos < len(dtb_blob):
        if dtb_blob[pos:pos + 4] != b"\xd0\x0d\xfe\xed":
            next_idx = dtb_blob.find(b"\xd0\x0d\xfe\xed", pos + 1)
            if next_idx == -1:
                break
            pos = next_idx
        try:
            totalsize, root = parse_fdt(dtb_blob[pos:])
            dtbs.append((pos, totalsize, root))
            pos += totalsize
        except Exception:
            pos += 4

    summary_lines = [
        f"vendor_boot.img: ver={ver}, page_size={page_size}, hdr_size={hdr_size}, ramdisk_size={ramdisk_size}, dtb_offset={hex(dtb_offset)}, dtb_size={dtb_size}, dtb_addr={hex(dtb_addr)}",
        f"Parsed {len(dtbs)} DTB(s) inside vendor_boot.dtb",
        ""
    ]

    key_pattern = re.compile(r"(reserved-memory|cont_splash|splash|framebuffer|display|interrupt-controller|timer|ufshc|usb|dwc3|kgsl|adreno|gmu|memory$|soc$)", re.I)

    for idx, (off, tsz, root) in enumerate(dtbs):
        model = root["props"].get("model", b"").rstrip(b"\x00").decode("utf-8", "replace")
        compat = root["props"].get("compatible", b"").replace(b"\x00", b", ").decode("utf-8", "replace").strip(", ")
        summary_lines.append(f"--- DTB #{idx} offset={hex(off)} size={tsz} model='{model}' compat='{compat}' ---")
        matches = find_nodes(root, lambda p, n: bool(key_pattern.search(n["name"])))
        for path, node in matches:
            # Skip deep child nodes of usb/display except key props
            if path.count("/") > 4 and not re.search(r"(cont_splash|splash|kgsl|adreno|gmu|ufshc|interrupt-controller|timer|dwc3)", node["name"], re.I):
                continue
            summary_lines.append(f"  [Node] {path}")
            for k in ("compatible", "reg", "ranges", "status", "interrupts", "qcom,chipid", "label"):
                if k in node["props"]:
                    summary_lines.append(f"    {format_prop(k, node['props'][k])}")
        summary_lines.append("")

    (EXTRACTED / "vendor_boot_dt_summary.txt").write_text("\n".join(summary_lines), encoding="utf-8")
    return dtbs, summary_lines


def extract_fv_dxes(elf_name: str, out_fv_name: str):
    data = (ROM_IMAGES / elf_name).read_bytes()
    dxes = []
    fv_size = 0
    for m in re.finditer(b"\x5d\x00\x00", data):
        off = m.start()
        try:
            dec = lzma.LZMADecompressor(lzma.FORMAT_ALONE).decompress(data[off:off + 8000000])
            if len(dec) > 65536 and (b"_FVH" in dec or b".dll" in dec):
                (EXTRACTED / out_fv_name).write_bytes(dec)
                fv_size = len(dec)
                dxes = sorted(set(x.decode("ascii", "replace") for x in re.findall(rb"[A-Za-z0-9_]+\.dll", dec)))
                break
        except Exception:
            pass
    if not dxes:
        # fallback raw scan
        dxes = sorted(set(x.decode("ascii", "replace") for x in re.findall(rb"[A-Za-z0-9_]+\.dll", data)))
    return fv_size, dxes


def main():
    xbl_count, xbl_lines = extract_xbl_config()
    dtbs, vb_lines = extract_vendor_boot_dtb()
    uefi_fv_sz, uefi_dxes = extract_fv_dxes("uefi.elf", "uefi_fv.bin")
    imgfv_sz, imgfv_dxes = extract_fv_dxes("imagefv.elf", "imagefv_fv.bin")

    # Build concise markdown report
    md = [
        "# Redmi Turbo 4 Pro (`onyx`) — Extracted Hardware Profile",
        "",
        "Extracted from Fastboot ROM `OS4.0.4.0.XOLCNXM` (Android 17 / HyperOS 4).",
        "",
        "## 1. `vendor_boot.img` & Device Tree Summary",
        f"- Parsed **{len(dtbs)}** DTB blob(s) -> saved to `extracted/vendor_boot.dtb` and `extracted/vendor_boot_dt_summary.txt`.",
        "",
        "### Key Hardware Nodes (from DTB #0):",
    ]

    if dtbs:
        _, _, root0 = dtbs[0]
        important = find_nodes(root0, lambda p, n: bool(re.search(r"^(reserved-memory|memory@|interrupt-controller@|timer@|.*cont_splash|.*framebuffer|.*ufshc|.*kgsl-3d0|.*dwc3|.*usb@)", n["name"], re.I)) or "cont_splash" in n["name"].lower())
        for path, node in important[:40]:
            md.append(f"- `{path}`")
            for k in ("compatible", "reg", "interrupts", "qcom,chipid"):
                if k in node["props"]:
                    md.append(f"  - `{format_prop(k, node['props'][k])}`")

    md.extend([
        "",
        "## 2. `xbl_config.elf` Embedded FDTs",
        f"- Found **{xbl_count}** embedded FDT blob(s) -> saved to `extracted/xbl_config_fdt.txt`.",
        "",
        "## 3. Qualcomm UEFI DXE Inventory",
        f"- `uefi.elf` decompressed FV: **{uefi_fv_sz:,} bytes** (`extracted/uefi_fv.bin`), **{len(uefi_dxes)}** `.dll` modules:",
        "  - `" + "`, `".join(uefi_dxes) + "`",
        f"- `imagefv.elf` decompressed FV: **{imgfv_sz:,} bytes** (`extracted/imagefv_fv.bin`), **{len(imgfv_dxes)}** `.dll` modules:",
        "  - `" + "`, `".join(imgfv_dxes) + "`" if imgfv_dxes else "- `imagefv.elf`: no LZMA FV `.dll` list found",
    ])

    (DOCS / "onyx_hardware_profile.md").write_text("\n".join(md), encoding="utf-8")
    print(f"SUCCESS: xbl_fdt={xbl_count}, vendor_dtbs={len(dtbs)}, uefi_dxes={len(uefi_dxes)}, imagefv_dxes={len(imgfv_dxes)}")


if __name__ == "__main__":
    main()
