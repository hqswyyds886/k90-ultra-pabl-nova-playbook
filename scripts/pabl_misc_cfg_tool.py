#!/usr/bin/env python3
"""pabl_misc_cfg_tool.py - read/patch PABL-FB POST_ABL_MISC_CFG at misc+0x1000.

Layout (32 bytes, little-endian):
  0x00 magic 'PABL' (0x4C424150)
  0x04 version u16 (1)
  0x06 primary_boot_esp  (0=PABL-FB, 1=UEFI ESP, 2=Android)
  0x07 one_shot_action   (0=none, 1=PABL-FB, 2=Android, 3=ESP)
  0x08 disable_screen_log (0=enabled, 1=disabled)   <-- 1 hides boot log
  0x09 record_early_klog  (0=off, 1=on)
  0x0A ui_language        (0=EN, 1=ZH)
  0x0B boot_wdog_mode     (0=default, 1=off, 2=on)
  0x0C avb2_passthrough
  0x0D no_avb_orange_mode
  0x0E license_terms_accepted
  0x0F ui_profile
  0x10 color_mode
  0x11..0x1B reserved[11]
  0x1C crc32 (IEEE over 0x00..0x1B)
"""
import argparse, struct, sys, zlib

OFF = 0x1000
MAGIC = 0x4C424150  # "PABL"


def parse(buf):
    if len(buf) < OFF + 32:
        raise SystemExit("file too small (<0x1020 bytes)")
    b = buf[OFF:OFF + 32]
    magic, ver = struct.unpack_from("<IH", b, 0)
    if magic != MAGIC:
        raise SystemExit(f"bad magic at 0x{OFF:x}: 0x{magic:08x} (expected PABL)")
    if ver != 1:
        raise SystemExit(f"unsupported version {ver}")
    crc_stored = struct.unpack_from("<I", b, 28)[0]
    crc_calc = zlib.crc32(b[:28]) & 0xFFFFFFFF
    fields = {
        "primary_boot_esp": b[6], "one_shot_action": b[7],
        "disable_screen_log": b[8], "record_early_klog": b[9],
        "ui_language": b[10], "boot_wdog_mode": b[11],
        "avb2_passthrough": b[12], "no_avb_orange_mode": b[13],
        "license_terms_accepted": b[14], "ui_profile": b[15],
        "color_mode": b[16], "reserved": b[17:28].hex(),
    }
    return fields, crc_stored, crc_calc


def patch(buf, updates):
    b = bytearray(buf[OFF:OFF + 32])
    for off, val in updates.items():
        b[off] = val
    crc = zlib.crc32(bytes(b[:28])) & 0xFFFFFFFF
    struct.pack_into("<I", b, 28, crc)
    out = bytearray(buf)
    out[OFF:OFF + 32] = b
    return bytes(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("file")
    ap.add_argument("--out")
    ap.add_argument("--set-disable-screen-log", type=int, choices=[0, 1])
    ap.add_argument("--set-record-early-klog", type=int, choices=[0, 1])
    ap.add_argument("--set-primary-boot", type=int, choices=[0, 1, 2])
    a = ap.parse_args()

    buf = open(a.file, "rb").read()
    fields, stored, calc = parse(buf)
    print("fields:", fields)
    print(f"crc stored=0x{stored:08x} calc=0x{calc:08x} {'OK' if stored == calc else 'MISMATCH'}")

    updates = {}
    if a.set_disable_screen_log is not None:
        updates[8] = a.set_disable_screen_log
    if a.set_record_early_klog is not None:
        updates[9] = a.set_record_early_klog
    if a.set_primary_boot is not None:
        updates[6] = a.set_primary_boot

    if not updates:
        return
    if stored != calc:
        raise SystemExit("CRC mismatch in source block; refuse to patch")

    out = patch(buf, updates)
    new_fields, ns, nc = parse(out)
    print("new   :", new_fields)
    print(f"new crc stored=0x{ns:08x} calc=0x{nc:08x}")
    if a.out:
        open(a.out, "wb").write(out)
        print("written:", a.out, len(out))


if __name__ == "__main__":
    main()
