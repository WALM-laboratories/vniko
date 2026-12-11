"""Generate the XMB descriptor for the existing unencrypted OneShot profile."""

import argparse
import struct
from pathlib import Path


def build_sfo(directory):
    fields = {
        "CATEGORY": (0x0204, b"MS\0", 4),
        "PARENTAL_LEVEL": (0x0404, struct.pack("<I", 1), 4),
        "SAVEDATA_DETAIL": (0x0204, b"OneShot game progress and settings.\0", 1024),
        "SAVEDATA_DIRECTORY": (0x0204, directory.encode("ascii") + b"\0", 64),
        "SAVEDATA_FILE_LIST": (0x0004, bytes(32 * 99), 32 * 99),
        "SAVEDATA_PARAMS": (0x0004, bytes(128), 128),
        "SAVEDATA_TITLE": (0x0204, b"OneShot saved data\0", 128),
        "TITLE": (0x0204, b"OneShot: World Machine Edition\0", 128),
    }
    keys, values, entries = bytearray(), bytearray(), bytearray()
    for name, (kind, data, capacity) in sorted(fields.items()):
        if len(data) > capacity:
            raise ValueError(f"{name} exceeds its SFO field capacity")
        entries.extend(struct.pack("<HHIII", len(keys), kind, len(data), capacity, len(values)))
        keys.extend(name.encode("ascii") + b"\0")
        values.extend(data.ljust(capacity, b"\0"))
    keys.extend(bytes(-len(keys) % 4))
    key_start = 20 + len(entries)
    header = struct.pack("<4s4I", b"\x00PSF", 0x101, key_start,
                         key_start + len(keys), len(fields))
    return header + entries + keys + values


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("directory")
    args = parser.parse_args()
    args.output.write_bytes(build_sfo(args.directory))
