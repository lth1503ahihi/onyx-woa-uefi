#!/usr/bin/env python3
import struct
import uuid
from pathlib import Path

FV_BIN = Path("/mnt/c/Users/Administrator/.gemini/antigravity/scratch/onyx-woa-uefi/extracted/uefi_fv.bin")
OUT_DIR = Path("/root/mu_aloha_platforms/Platforms/TunaPkg/Device/xiaomi-onyx/Binaries")

EFI_FV_FILETYPE_DRIVER = 0x07
EFI_FV_FILETYPE_COMBINED_MM_DXE = 0x09
EFI_FV_FILETYPE_APPLICATION = 0x06

SEC_PE32 = 0x10
SEC_DXE_DEPEX = 0x13
SEC_USER_INTERFACE = 0x15


def align8(n: int) -> int:
    return (n + 7) & ~7


def align4(n: int) -> int:
    return (n + 3) & ~3


def parse_sections(buf: bytes):
    pos = 0
    pe32 = None
    depex = None
    ui_name = None
    while pos + 4 <= len(buf):
        sz_bytes = buf[pos:pos + 3]
        sec_size = sz_bytes[0] | (sz_bytes[1] << 8) | (sz_bytes[2] << 16)
        sec_type = buf[pos + 3]
        hdr_len = 4
        if sec_size == 0xFFFFFF and pos + 8 <= len(buf):
            sec_size = struct.unpack("<I", buf[pos + 4:pos + 8])[0]
            hdr_len = 8
        if sec_size < hdr_len or pos + sec_size > len(buf):
            break
        payload = buf[pos + hdr_len:pos + sec_size]
        if sec_type == SEC_PE32:
            pe32 = payload
        elif sec_type == SEC_DXE_DEPEX:
            depex = payload
        elif sec_type == SEC_USER_INTERFACE:
            ui_name = payload.decode("utf-16le", "ignore").rstrip("\x00")
        pos = align4(pos + sec_size)
    return ui_name, pe32, depex


def main():
    data = FV_BIN.read_bytes()
    fvh_off = data.find(b"_FVH")
    if fvh_off < 0x28:
        raise RuntimeError("_FVH signature not found")
    fv_base = fvh_off - 0x28
    fv_len = struct.unpack("<Q", data[fv_base + 0x20:fv_base + 0x28])[0]
    hdr_len = struct.unpack("<H", data[fv_base + 0x30:fv_base + 0x32])[0]
    fv_end = min(len(data), fv_base + fv_len)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    pos = align8(fv_base + hdr_len)
    extracted = []

    while pos + 24 <= fv_end:
        # Check empty flash (all 0xFF)
        if data[pos:pos + 24] == b"\xff" * 24:
            break
        guid_bytes = data[pos:pos + 16]
        guid_str = str(uuid.UUID(bytes_le=guid_bytes)).upper()
        ftype = data[pos + 18]
        attr = data[pos + 19]
        fsize = data[pos + 20] | (data[pos + 21] << 8) | (data[pos + 22] << 16)
        fstate = data[pos + 23]
        ffs_hdr_len = 24
        if (attr & 0x01) and pos + 32 <= fv_end:  # FFS_ATTRIB_LARGE_FILE
            fsize = struct.unpack("<Q", data[pos + 24:pos + 32])[0]
            ffs_hdr_len = 32
        if fsize < ffs_hdr_len or pos + fsize > fv_end:
            break

        if ftype in (EFI_FV_FILETYPE_DRIVER, EFI_FV_FILETYPE_COMBINED_MM_DXE):
            ui_name, pe32, depex = parse_sections(data[pos + ffs_hdr_len:pos + fsize])
            if ui_name and pe32 and pe32[:2] == b"MZ":
                safe_name = ui_name.replace(" ", "_")
                d = OUT_DIR / safe_name
                d.mkdir(parents=True, exist_ok=True)
                (d / f"{safe_name}.efi").write_bytes(pe32)
                inf_lines = [
                    "[Defines]",
                    "  INF_VERSION                    = 0x0001001B",
                    f"  BASE_NAME                      = {safe_name}",
                    f"  FILE_GUID                      = {guid_str}",
                    "  MODULE_TYPE                    = DXE_DRIVER",
                    "  VERSION_STRING                 = 1.0",
                    "",
                    "[Binaries.AARCH64]",
                    f"  PE32|{safe_name}.efi|*",
                ]
                if depex is not None:
                    (d / f"{safe_name}.depex").write_bytes(depex)
                    inf_lines.append(f"  DXE_DEPEX|{safe_name}.depex|*")
                (d / f"{safe_name}.inf").write_text("\n".join(inf_lines) + "\n", encoding="utf-8")
                extracted.append(safe_name)

        pos = align8(pos + fsize)

    print(f"EXTRACTED_COUNT={len(extracted)}")
    print("DXES=" + ", ".join(sorted(extracted)))


if __name__ == "__main__":
    main()
