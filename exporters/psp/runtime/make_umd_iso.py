#!/usr/bin/env python3
"""Create a UMD (PSP) ISO9660 image.

PSP UMD discs use CD-ROM XA directory records: every record ends with the same
14-byte XA extension the PlayStation uses (owner id, XA attributes, the "XA"
signature, a file number and five reserved bytes).  Sony's ``sceIsofs`` driver
reads the XA attributes to decide whether an entry is a file or a directory.
Plain ISO9660 images written by xorriso/mkisofs have no XA extension, so the
driver mis-parses the directory records and the console reports 80010002
("cannot start the game") even though emulators such as PPSSPP read the image
just fine.

The layout mirrors UMDGen v4.00, the tool the PSP scene uses to build bootable
images:

  sectors 0-15    14 zero sectors, then 2 sectors filled with 0x20
  sector 16       primary volume descriptor (disc id in its application area)
  sector 17       volume descriptor set terminator
  sectors 18-21   path tables L, L, M, M
  sector 22+      directory record areas (root first, then each directory)
  then file data, every file padded to a 16-sector boundary
"""

import argparse
import os
import shutil
import struct
import sys
from datetime import datetime, timezone
from pathlib import Path

SECTOR = 2048
# Sector 16 holds the PVD, 17 the volume descriptor set terminator.  The four
# path table copies follow at 18, then the first directory starts after them:
# a path table longer than one sector needs four more sectors, not one, and the
# directories used to be written over the M copies.
PATH_TABLE_LBA = 18

# CD-ROM XA directory record extension (14 bytes).
XA_FILE = bytes.fromhex("000000000D55584100" "0000000000")
XA_DIR = bytes.fromhex("000000008D55584100" "0000000000")
assert len(XA_FILE) == 14 and len(XA_DIR) == 14

# file unit size 0, interleave gap 0, volume sequence number 1 (both endian)
RECORD_BLOCK = b"\x00\x00\x01\x00\x00\x01"
# volume set size 1, volume sequence number 1, logical block size 0x800
PVD_TEMPLATE = bytes.fromhex("0100000101000001000808" "00")


def le32(value):
    return struct.pack("<I", value)


def be32(value):
    return struct.pack(">I", value)


def le16(value):
    return struct.pack("<H", value)


def be16(value):
    return struct.pack(">H", value)


def sectors_of(size):
    return max(1, (size + SECTOR - 1) // SECTOR)


def record_length(name):
    """Directory record length: header, padded name and the XA extension."""
    length = len(name)
    padded = length if (33 + length) % 2 == 0 else length + 1
    return 33 + padded + len(XA_FILE)


def make_date(moment):
    return bytes(
        [
            max(0, min(255, moment.year - 1900)),
            moment.month,
            moment.day,
            moment.hour,
            moment.minute,
            moment.second,
            0x24,
        ]
    )


class Entry:
    __slots__ = ("name", "parent", "children", "files", "lba", "size", "path")

    def __init__(self, name, parent, path):
        self.name = name
        self.parent = parent
        self.children = {}
        self.files = {}
        self.lba = 0
        self.size = 0
        self.path = path


class File:
    __slots__ = ("name", "parent", "source", "size", "lba")

    def __init__(self, name, parent, source, size):
        self.name = name
        self.parent = parent
        self.source = source
        self.size = size
        self.lba = 0


class Tree:
    def __init__(self):
        self.root = Entry("", None, "")
        self.root.parent = self.root
        self.dirs = [self.root]

    def directory(self, iso_path):
        """Return (creating as needed) the directory for an ISO path."""
        current = self.root
        for part in [p for p in iso_path.split("/") if p]:
            if part in current.files:
                raise SystemExit(f"error: '{part}' is a file, cannot use it as a directory")
            child = current.children.get(part)
            if child is None:
                child = Entry(part, current, f"{current.path}/{part}" if current.path else part)
                current.children[part] = child
                self.dirs.append(child)
            current = child
        return current

    def add_file(self, iso_path, source):
        source = Path(source)
        if not source.is_file():
            raise SystemExit(f"error: missing file: {source}")
        parent_path, _, name = iso_path.rpartition("/")
        parent = self.directory(parent_path)
        if name in parent.children:
            raise SystemExit(f"error: '{iso_path}' is a directory in the image")
        parent.files[name] = File(name, parent, source, source.stat().st_size)

    def add_tree(self, iso_path, source):
        source = Path(source)
        if source.is_file():
            self.add_file(iso_path, source)
            return
        if not source.is_dir():
            raise SystemExit(f"error: missing path: {source}")
        self.directory(iso_path)
        for child in sorted(source.iterdir(), key=lambda p: p.name):
            self.add_tree(f"{iso_path.rstrip('/')}/{child.name}", child)

    def files(self):
        out = []
        for entry in self.dirs:
            out.extend(entry.files.values())
        return out


def sort_key(name):
    # UMDGen orders both directory records and file data by name.
    return name.lower()


def compute_directory_size(entry):
    size = 48 + 48
    names = sorted(list(entry.files) + list(entry.children), key=sort_key)
    for name in names:
        length = record_length(name)
        in_sector = size & (SECTOR - 1)
        if in_sector + length > SECTOR:
            size = (size + SECTOR - 1) // SECTOR * SECTOR
        size += length
    return size


def assign_layout(tree, padding, first_data_lba):
    for entry in tree.dirs:
        entry.size = sectors_of(compute_directory_size(entry))
        entry.size *= SECTOR

    next_lba = first_data_lba
    for entry in tree.dirs:
        entry.lba = next_lba
        next_lba += entry.size // SECTOR

    files = tree.files()
    files.sort(key=lambda f: (sort_key(f.name), f.name))
    for item in files:
        item.lba = next_lba
        if not item.size:
            # An empty file needs no extent.  The probe tree uses zero-length
            # files so a directory can be grown to a target size without paying
            # the 16-sector padding for every entry.
            continue
        count = sectors_of(item.size)
        if padding == "umd":
            next_lba = (next_lba + count + 15) & ~15
        else:
            next_lba += count
    return next_lba, files


def directory_record(name, lba, size, date, is_dir):
    encoded = name.encode("ascii")
    total = record_length(name)
    payload = bytearray(total)
    payload[0] = total
    payload[1] = 0
    payload[2:6] = le32(lba)
    payload[6:10] = be32(lba)
    payload[10:14] = le32(size)
    payload[14:18] = be32(size)
    payload[18:25] = date
    payload[25] = 0x02 if is_dir else 0x00
    payload[26:32] = RECORD_BLOCK
    payload[32] = len(encoded)
    payload[33 : 33 + len(encoded)] = encoded
    xa_at = 33 + len(encoded)
    if xa_at % 2:
        xa_at += 1
    payload[xa_at : xa_at + 14] = XA_DIR if is_dir else XA_FILE
    assert len(payload) == total
    return bytes(payload)


def dot_record(lba, size, date, name_byte):
    payload = bytearray(48)
    payload[0] = 48
    payload[1] = 0
    payload[2:6] = le32(lba)
    payload[6:10] = be32(lba)
    payload[10:14] = le32(size)
    payload[14:18] = be32(size)
    payload[18:25] = date
    payload[25] = 0x02
    payload[26:32] = RECORD_BLOCK
    payload[32] = 1
    payload[33] = name_byte
    payload[34:48] = XA_DIR
    assert len(payload) == 48
    return bytes(payload)


def build_directory(entry, date):
    chunks = [
        dot_record(entry.lba, entry.size, date, 0x00),
        dot_record(entry.parent.lba, entry.parent.size, date, 0x01),
    ]
    names = sorted(list(entry.files) + list(entry.children), key=sort_key)
    for name in names:
        item = entry.files.get(name)
        if item is not None:
            chunks.append(directory_record(name, item.lba, item.size, date, False))
        else:
            child = entry.children[name]
            chunks.append(directory_record(name, child.lba, child.size, date, True))

    payload = bytearray(entry.size)
    position = 0
    for chunk in chunks:
        in_sector = position & (SECTOR - 1)
        if in_sector + len(chunk) > SECTOR:
            position = (position + SECTOR - 1) // SECTOR * SECTOR
        payload[position : position + len(chunk)] = chunk
        position += len(chunk)
    assert position <= entry.size
    return payload


def path_table_payload(tree, big_endian):
    extent = be32 if big_endian else le32
    number = be16 if big_endian else le16
    # ISO9660 path numbers are assigned by depth, then parent, then name.
    # Keep directory extents independent of this order.
    entries = [tree.root]
    for parent in entries:
        entries.extend(parent.children[name] for name in sorted(parent.children))
    index = {entry: position + 1 for position, entry in enumerate(entries)}
    payload = bytearray()
    payload.append(1)
    payload.append(0)
    payload += extent(tree.root.lba)
    payload += number(1)
    payload += b"\x00\x00"
    for entry in entries[1:]:
        name = entry.name.encode("ascii")
        payload.append(len(name))
        payload.append(0)
        payload += extent(entry.lba)
        payload += number(index[entry.parent])
        payload += name
        if len(name) & 1:
            payload.append(0)
    return bytes(payload)


def build_path_table(tree, big_endian):
    payload = path_table_payload(tree, big_endian)
    padded = bytearray(sectors_of(len(payload)) * SECTOR)
    padded[: len(payload)] = payload
    return bytes(padded)


def build_pvd(tree, total_sectors, volume_label, system_id, umd_data, build_date,
              path_table_sectors):
    path_table_size = len(path_table_payload(tree, big_endian=False))

    pvd = bytearray(SECTOR)
    pvd[0] = 1
    pvd[1:6] = b"CD001"
    pvd[6] = 1
    pvd[7] = 0
    pvd[8:40] = system_id.encode("ascii").ljust(32, b" ")[:32]
    pvd[40:72] = volume_label.encode("ascii").ljust(32, b" ")[:32]
    pvd[80:84] = le32(total_sectors)
    pvd[84:88] = be32(total_sectors)
    pvd[120:132] = PVD_TEMPLATE
    pvd[132:136] = le32(path_table_size)
    pvd[136:140] = be32(path_table_size)
    pvd[140:144] = le32(PATH_TABLE_LBA)
    pvd[144:148] = le32(PATH_TABLE_LBA + path_table_sectors)
    pvd[148:152] = be32(PATH_TABLE_LBA + 2 * path_table_sectors)
    pvd[152:156] = be32(PATH_TABLE_LBA + 3 * path_table_sectors)

    root = tree.root
    pvd[156] = 34
    pvd[157] = 0
    pvd[158:162] = le32(root.lba)
    pvd[162:166] = be32(root.lba)
    pvd[166:170] = le32(root.size)
    pvd[170:174] = be32(root.size)
    pvd[174:181] = make_date(build_date)
    pvd[181] = 0x02
    pvd[182:188] = RECORD_BLOCK
    pvd[188] = 1
    pvd[189] = 0

    pvd[190:318] = b" " * 128
    pvd[318:446] = b" " * 128
    pvd[446:574] = b" " * 128
    pvd[574:702] = system_id.encode("ascii").ljust(128, b" ")[:128]

    pvd[702:813] = b" " * 111
    stamp = build_date.strftime("%Y%m%d%H%M%S") + "00"
    pvd[813:829] = stamp.encode("ascii")
    pvd[829] = 0x24
    for offset in (830, 847, 864):
        pvd[offset : offset + 16] = b"0000000000000000"
        pvd[offset + 16] = 0
    pvd[881] = 2
    pvd[882] = 0

    # UMD_DATA.BIN is embedded in the primary volume descriptor: sony's
    # filesystem driver and PRO/ARK's isoGetTitleId() read the disc id from
    # 0x8373 (sector 16, offset 883) and expect the UMD_DATA.BIN record there.
    head = bytearray(b" " * 141)
    head[: min(141, len(umd_data))] = umd_data[:141]
    pvd[883:1024] = head
    tail = bytearray(371)
    if len(umd_data) > 141:
        chunk = umd_data[141:512]
        tail[: len(chunk)] = chunk
    pvd[1024:1395] = tail
    return bytes(pvd)


def copy_file(source, target, size):
    with open(source, "rb") as src:
        remaining = size
        while remaining:
            chunk = src.read(min(1 << 20, remaining))
            if not chunk:
                raise SystemExit(f"error: '{source}' shrank while writing the image")
            target.write(chunk)
            remaining -= len(chunk)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("output", type=Path, help="ISO image to write")
    parser.add_argument("--add", action="append", default=[], metavar="ISO_PATH=SOURCE",
                        help="add a file or a directory tree at ISO_PATH (repeatable)")
    parser.add_argument("--label", default="ONESHOT", help="volume label (32 chars max)")
    parser.add_argument("--system-id", default="PSP GAME", help="system/application id")
    parser.add_argument("--umd-data", type=Path, help="UMD_DATA.BIN to embed in the PVD")
    parser.add_argument("--padding", choices=("umd", "none"), default="umd",
                        help="pad file data to 16-sector boundaries (default: umd)")
    parser.add_argument("--date", help="build timestamp (ISO 8601), default: now")
    args = parser.parse_args(argv)

    if len(args.label) > 32:
        parser.error("--label is limited to 32 characters")

    umd_data = b""
    if args.umd_data:
        umd_data = args.umd_data.read_bytes().rstrip(b"\x00\r\n")
        if len(umd_data) > 512:
            parser.error(f"{args.umd_data}: UMD_DATA.BIN is larger than 512 bytes")

    tree = Tree()
    for graft in args.add:
        iso_path, separator, source = graft.partition("=")
        if not separator or not iso_path or not source:
            parser.error(f"--add expects ISO_PATH=SOURCE, got '{graft}'")
        tree.add_tree(iso_path.strip("/"), source)

    if not tree.files():
        parser.error("no files were added")

    build_date = datetime.now(timezone.utc)
    if args.date:
        build_date = datetime.fromisoformat(args.date)

    path_table_sectors = sectors_of(len(path_table_payload(tree, big_endian=False)))
    first_data_lba = PATH_TABLE_LBA + 4 * path_table_sectors
    total_sectors, files = assign_layout(tree, args.padding, first_data_lba)
    pvd = build_pvd(
        tree, total_sectors, args.label, args.system_id, umd_data, build_date,
        path_table_sectors,
    )
    path_table = build_path_table(tree, big_endian=False)

    date = make_date(build_date)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    tmp = args.output.with_name(args.output.name + ".tmp")
    zero = bytes(SECTOR)
    space = b" " * SECTOR

    with open(tmp, "wb") as image:
        image.write(zero * 14)
        image.write(space * 2)
        image.write(pvd)
        terminator = bytearray(SECTOR)
        terminator[0] = 0xFF
        terminator[1:6] = b"CD001"
        terminator[6] = 1
        image.write(terminator)

        big = build_path_table(tree, big_endian=True)
        image.write(path_table)
        image.write(path_table)
        image.write(big)
        image.write(big)

        for entry in tree.dirs:
            image.seek(entry.lba * SECTOR)
            image.write(build_directory(entry, date))

        for item in files:
            image.seek(item.lba * SECTOR)
            if item.size:
                copy_file(item.source, image, item.size)
            remainder = image.tell() % SECTOR
            if remainder:
                image.write(zero[: SECTOR - remainder])

        image.seek(0, os.SEEK_END)
        expected = total_sectors * SECTOR
        if image.tell() > expected:
            raise SystemExit(f"error: image overflow ({image.tell()} > {expected} bytes)")
        image.write(zero * ((expected - image.tell() + SECTOR - 1) // SECTOR))

    tmp.replace(args.output)

    print(
        f"{args.output}: UMD image, {total_sectors} sectors "
        f"({total_sectors * SECTOR} bytes), {len(files)} files, "
        f"{len(tree.dirs)} directories, disc id "
        f"{umd_data[:10].decode('ascii', 'replace')}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
