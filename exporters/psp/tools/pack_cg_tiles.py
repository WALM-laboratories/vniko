#!/usr/bin/env python3
"""Prepare lossless horizontal RGBA tiles for PSP CG loading."""

import argparse
import ctypes
import ctypes.util
import struct
import sys
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "runtime"))
from prepare_textures import GEOMETRY, TEXTURE_HEADER, texture_offset


TILE_ROWS = 64
HEADER = struct.Struct("<4s4I")
BLOCK_LENGTH = struct.Struct("<I")
PILOT_ART = Path("pictures/cg_niko_in_bed_zoom.xnb")


def load_lz4():
    name = ctypes.util.find_library("lz4")
    if not name:
        raise ValueError("host liblz4 is required for LZ4 CG tiles")
    library = ctypes.CDLL(name)
    for function in (library.LZ4_compress_default, library.LZ4_decompress_safe):
        function.argtypes = (ctypes.c_char_p, ctypes.c_void_p, ctypes.c_int, ctypes.c_int)
        function.restype = ctypes.c_int
    return library


def pack_tiles(pixels, logical, stored, compress=False, *, lz4=None):
    width, height = stored
    if not (1 <= width <= 512 and 1 <= height <= 512
            and width <= logical[0] <= 8192 and height <= logical[1] <= 8192
            and len(pixels) == width * height * 4):
        raise ValueError("invalid CG geometry or RGBA length")
    output = bytearray(HEADER.pack(b"PTL4" if lz4 else b"PTL1", *logical, *stored))
    stride = width * 4
    for row in range(0, height, TILE_ROWS):
        block = pixels[row * stride:(row + TILE_ROWS) * stride]
        if lz4:
            dest = ctypes.create_string_buffer(len(block) - 1)
            length = lz4.LZ4_compress_default(block, dest, len(block), len(dest))
            if length:
                block = dest.raw[:length]
        elif compress:
            compressed = zlib.compress(block, level=6)
            if len(compressed) < len(block):
                block = compressed
        output.extend(BLOCK_LENGTH.pack(len(block)))
        output.extend(block)
    return bytes(output)


def unpack_xnb(data):
    logical = None
    if (len(data) >= 22 and data[-GEOMETRY.size:-8] == b"PSPX"
            and struct.unpack_from("<I", data, 6)[0] == len(data) - GEOMETRY.size):
        _, width, height = GEOMETRY.unpack(data[-GEOMETRY.size:])
        logical = (width, height)
        data = data[:-GEOMETRY.size]
    offset = texture_offset(data)
    if offset is None:
        raise ValueError("expected an XNB Texture2D")
    surface, width, height, mips, length = TEXTURE_HEADER.unpack_from(data, offset)
    start = offset + TEXTURE_HEADER.size
    if surface != 0 or mips < 1 or length != width * height * 4 or start + length > len(data):
        raise ValueError("expected an XNB RGBA level-0 payload")
    return data[start:start + length], logical or (width, height), (width, height)


def stage_candidate(content):
    xnb = content / PILOT_ART
    pixels, logical, stored = unpack_xnb(xnb.read_bytes())
    xnb.with_suffix(".xnb.ptl4").write_bytes(
        pack_tiles(pixels, logical, stored, lz4=load_lz4()))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("xnb", type=Path, nargs="?")
    parser.add_argument("prefix", type=Path, nargs="?")
    parser.add_argument("--lz4", action="store_true", help="also build a low-cost LZ4 variant")
    parser.add_argument("--candidate-content", type=Path, help="stage the measured asset beside its XNB")
    args = parser.parse_args()
    try:
        if args.candidate_content:
            if args.xnb or args.prefix or args.lz4:
                parser.error("--candidate-content cannot be combined with probe arguments")
            stage_candidate(args.candidate_content)
            return
        if not args.xnb or not args.prefix:
            parser.error("specify both xnb and prefix for the probe")
        pixels, logical, stored = unpack_xnb(args.xnb.read_bytes())
        raw = pack_tiles(pixels, logical, stored, False)
        compressed = pack_tiles(pixels, logical, stored, True)
        # The baseline also carries geometry, followed by one row-major RGBA payload.
        args.prefix.with_suffix(".rgba").write_bytes(
            HEADER.pack(b"RAW1", *logical, *stored) + pixels)
        args.prefix.with_suffix(".tiles").write_bytes(raw)
        args.prefix.with_suffix(".ztile").write_bytes(compressed)
        if args.lz4:
            args.prefix.with_suffix(".lz4tile").write_bytes(
                pack_tiles(pixels, logical, stored, lz4=load_lz4()))
    except (OSError, ValueError, struct.error) as error:
        parser.exit(1, f"{args.candidate_content or args.xnb}: {error}\n")


if __name__ == "__main__":
    main()
