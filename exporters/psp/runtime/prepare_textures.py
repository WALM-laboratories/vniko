#!/usr/bin/env python3
"""Stage PSP content with smaller RGBA XNB textures and original coordinates."""

import argparse
import shutil
import struct
import tempfile
from pathlib import Path

from PIL import Image

XNB_HEADER = struct.Struct("<3sBBBI")
TEXTURE_HEADER = struct.Struct("<5I")
GEOMETRY = struct.Struct("<4sII")
READER = b"Microsoft.Xna.Framework.Content.Texture2DReader"
ATLAS_DIRS = {
    "tilesets", "autotiles", "npc", "lightmaps", "ui", "glyphs",
    "facepics", "item_icons", "portraits",
}
ART_SIZE = (240, 180)
BOOT_LOGOS = {
    Path("the_world_machine/felix.xnb"),
    Path("partner_logos/futurecat_white.xnb"),
    Path("partner_logos/komodo_white.xnb"),
}
WAKE_FRAMES = {f"cg_wake{i}" for i in range(1, 6)}
ZOOM_FRAMES = {"cg_niko_in_bed_zoom", "cg_niko_in_bed_zoom_en"}
INDEXED_SPRITES = {Path("npc/vehicle_blue_minecart_square.xnb")}
ATLAS_MAX_SIDE = 256
ATLAS_MAX_PIXELS = ATLAS_MAX_SIDE * ATLAS_MAX_SIDE
LOCATION_ATLAS_DIRS = {"tilesets", "autotiles"}


def texture_offset(data):
    """Return the Texture2D header offset, or None for other XNB objects."""
    magic, _, version, flags, size = XNB_HEADER.unpack_from(data)
    if magic != b"XNB" or version not in (4, 5) or size != len(data):
        raise ValueError("invalid XNB header")
    if flags & 0xC0:
        raise ValueError("compressed XNB is not supported by the PSP exporter")
    if data[10] != 1:
        return None  # SpriteFont has a multi-reader table and embedded geometry.
    cursor = 11
    length = 0
    for shift in range(0, 35, 7):
        value = data[cursor]
        cursor += 1
        length |= (value & 0x7F) << shift
        if value < 128:
            break
    else:
        raise ValueError("invalid XNB reader name length")
    reader = data[cursor:cursor + length].split(b",", 1)[0]
    if reader != READER:
        return None
    cursor += length + 4
    if data[cursor:cursor + 2] != b"\x00\x01":
        raise ValueError("unexpected Texture2D object table")
    return cursor + 2


def resize_texture(data, relative_path):
    """Return a converted file, or None when the original should be copied."""
    offset = texture_offset(data)
    if offset is None or relative_path.parts[0] == "transitions":
        return None  # Transition code consumes an exact 640x480 mask.
    surface, width, height, mips, length = TEXTURE_HEADER.unpack_from(data, offset)
    start = offset + TEXTURE_HEADER.size
    if surface != 0 or not (1 <= width <= 8192 and 1 <= height <= 8192):
        raise ValueError(f"unsupported Texture2D: format {surface}, {width}x{height}")
    if mips < 1 or length != width * height * 4 or start + length > len(data):
        raise ValueError("invalid level-0 payload")
    if relative_path.parts[0] in LOCATION_ATLAS_DIRS:
        return None  # Native GE pages preserve all 16×16 tile texels.
    wake_picture = relative_path.parts[0] == "pictures" and relative_path.stem in WAKE_FRAMES | {
        "cg_niko_in_bed_zoom", "cg_niko_in_bed_zoom_en", "cg_niko_in_bed_zoom_old",
    }
    category = next((part for part in relative_path.parts[:-1] if part in ATLAS_DIRS), "")
    atlas = category != ""
    if atlas:
        # Integer reductions keep 16px tile edges on the sampling grid.
        stored = (width, height)
        while max(stored) > ATLAS_MAX_SIDE or stored[0] * stored[1] > ATLAS_MAX_PIXELS:
            stored = ((stored[0] + 1) // 2, (stored[1] + 1) // 2)
        sampling = Image.Resampling.NEAREST
    else:
        if relative_path in BOOT_LOGOS:
            limit = (480, 272)
        else:
            limit = (384, 288) if wake_picture else ART_SIZE
        scale = min(limit[0] / width, limit[1] / height, 1)
        stored = (max(1, round(width * scale)), max(1, round(height * scale)))
        sampling = Image.Resampling.LANCZOS
    # A narrow image may already fit the non-atlas screen policy.
    if stored == (width, height):
        return None
    image = Image.frombytes("RGBA", (width, height), data[start:start + length])
    pixels = image.resize(stored, sampling).tobytes()
    header = bytearray(data[:start])
    struct.pack_into("<I", header, 6, start + len(pixels))
    TEXTURE_HEADER.pack_into(header, offset, surface, *stored, 1, len(pixels))
    return header + pixels + GEOMETRY.pack(b"PSPX", width, height)


def indexed_texture(data, *, sprite=False):
    offset = texture_offset(data)
    if offset is None:
        return None
    surface, width, height, _, length = TEXTURE_HEADER.unpack_from(data, offset)
    if sprite and 0 < width <= 512 and 0 < height <= 512:
        header = struct.pack("<4sHH", b"PT8S", width, height)
    else:
        header = {(320, 240): b"PT8W", (640, 480): b"PT8Z"}.get((width, height))
    if surface != 0 or header is None or length != width * height * 4:
        return None
    start = offset + TEXTURE_HEADER.size
    pixels = memoryview(data)[start:start + length]
    # GU_LINEAR can sample one texel beyond the image; GE page padding is
    # zero-filled and must match the transparent black of the RGBA upload.
    palette = {b"\0\0\0\0": 0}
    indices = bytearray()
    for i in range(0, length, 4):
        color = bytes(pixels[i:i + 4])
        index = palette.setdefault(color, len(palette))
        if index >= 256:
            return None
        indices.append(index)
    return header + b"".join(palette).ljust(1024, b"\0") + indices


def clear_tile_mask(data):
    offset = texture_offset(data)
    if offset is None:
        return None
    _, width, height, _, length = TEXTURE_HEADER.unpack_from(data, offset)
    if width % 16 or height < 16:
        return None
    start = offset + TEXTURE_HEADER.size
    alpha = data[start + 3:start + length:4]
    clear = bytearray()
    for y in range(0, height - 15, 16):
        for x in range(0, width, 16):
            left, right = max(0, x - 1), min(width, x + 17)
            top, bottom = max(0, y - 1), min(height, y + 17)
            # Keep edge texels available even if a caller uses linear filtering.
            clear.append(not any(any(alpha[row * width + left:row * width + right])
                                 for row in range(top, bottom)))
    if any(clear):
        return struct.pack("<4sHH", b"PT16", width, height) + clear
    return None


def stage_content(source, output):
    if not source.is_dir() or output == source or source in output.parents or output in source.parents:
        raise ValueError("content source and destination must be separate trees")
    output.parent.mkdir(parents=True, exist_ok=True)
    count = saved = 0
    with tempfile.TemporaryDirectory(prefix=".psp-content-", dir=output.parent) as temp:
        work = Path(temp) / "content"
        work.mkdir()
        for path in sorted(source.rglob("*")):
            relative = path.relative_to(source)
            target = work / relative
            if path.is_dir():
                target.mkdir()
                continue
            replacement = None
            if path.suffix.lower() == ".xnb":
                try:
                    original = path.read_bytes()
                    replacement = resize_texture(original, relative)
                    if relative.parts[0] in LOCATION_ATLAS_DIRS:
                        mask = clear_tile_mask(original)
                        if mask is not None:
                            target.with_suffix(".xnb.pt16").write_bytes(mask)
                    indexed_sprite = relative in INDEXED_SPRITES and replacement is None
                    indexed_cg = relative.parent == Path("pictures") and relative.stem in WAKE_FRAMES | ZOOM_FRAMES
                    if indexed_sprite or indexed_cg:
                        indexed = indexed_texture(original, sprite=indexed_sprite)
                        if indexed is not None:
                            target.with_suffix(".xnb.pt8").write_bytes(indexed)
                except (ValueError, IndexError, struct.error) as error:
                    raise ValueError(f"{path}: {error}") from error
            if replacement is None:
                shutil.copyfile(path, target)
            else:
                target.write_bytes(replacement)
                count += 1
                saved += path.stat().st_size - len(replacement)
        backup = Path(temp) / "previous"
        if output.exists():
            output.rename(backup)
        try:
            work.rename(output)
        except OSError:
            if backup.exists():
                backup.rename(output)
            raise
    print(f"PSP content: resized {count} textures, saved {saved:,} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    try:
        stage_content(args.source.resolve(), args.output.resolve())
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
