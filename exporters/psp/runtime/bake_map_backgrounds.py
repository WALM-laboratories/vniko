#!/usr/bin/env python3
"""Bake the immutable ground pass into independently loadable, lossless GE pages."""

import argparse
from bisect import bisect_right
from functools import lru_cache
import json
from pathlib import Path
import struct
import tempfile
import xml.etree.ElementTree as ET

from PIL import Image

from prepare_textures import TEXTURE_HEADER, texture_offset

TILE = 16
SIDE = 32  # 32 native tiles = one 512-texel GE page
HEADER = struct.Struct('<4sHHI')  # map size in tiles, total residual cell count
BLOCK = struct.Struct('<4HIH')  # cropped tile bounds, PT8S offset, residual count
LIVE = object()


def compose_cell(gids, tiles):
    """Preserve straight alpha: never preblend two translucent layers or a live tile."""
    result = None
    for gid in gids:
        tile = tiles[gid]
        if tile is LIVE:
            return LIVE
        if tile is None:
            continue
        if result is None:
            result = tile
            continue
        alpha = tile.getchannel('A')
        if alpha.getextrema()[0] == 255:
            result = tile
        elif any(alpha.histogram()[1:255]):
            return LIVE  # blending/quantization must happen in the original framebuffer
        else:
            result = result.copy()
            result.paste(tile, (0, 0), alpha)
    return result


def indexed_page(image):
    colors = image.getcolors(256)
    if colors is None:
        return None  # never approximate a color to make a page fit
    colors = sorted(color for _, color in colors)
    palette = b''.join(bytes(color) for color in colors).ljust(1024, b'\0')
    # The lookup uses native word order on both sides; on disk colors are RGBA bytes.
    lookup = {int.from_bytes(bytes(color), 'little'): i for i, color in enumerate(colors)}
    pixels = struct.iter_unpack('<I', image.tobytes())
    indices = bytes(lookup[color] for color, in pixels)
    return struct.pack('<4sHH', b'PT8S', *image.size) + palette + indices


def bake_block(cells, width, height, left, top):
    live, painted = [], []
    for y in range(top, min(top + SIDE, height)):
        for x in range(left, min(left + SIDE, width)):
            tile = cells[y * width + x]
            if tile is LIVE:
                live.append((y - top) * SIDE + x - left)
            elif tile is not None:
                painted.append((x, y, tile))
    if painted:
        x0 = min(x for x, _, _ in painted)
        y0 = min(y for _, y, _ in painted)
        w = max(x for x, _, _ in painted) - x0 + 1
        h = max(y for _, y, _ in painted) - y0 + 1
        image = Image.new('RGBA', (w * TILE, h * TILE))
        for x, y, tile in painted:
            image.paste(tile, ((x - x0) * TILE, (y - y0) * TILE))
        page = indexed_page(image)
        if page is not None:
            return (x0, y0, w, h), live, page
        live = sorted(live + [(y - top) * SIDE + x - left for x, y, _ in painted])
    return (0, 0, 0, 0), live, b''


def bake_cells(width, height, cells):
    blocks = [bake_block(cells, width, height, x, y)
              for y in range(0, height, SIDE) for x in range(0, width, SIDE)]
    if not any(page for _, _, page in blocks):
        return None
    live_count = sum(len(live) for _, live, _ in blocks)
    table = bytearray(HEADER.pack(b'PBG1', width, height, live_count))
    offset = HEADER.size + len(blocks) * BLOCK.size + live_count * 2
    for bounds, live, page in blocks:
        table.extend(BLOCK.pack(*bounds, offset if page else 0, len(live)))
        offset += len(page)
    for _, live, _ in blocks:
        table.extend(struct.pack(f'<{len(live)}H', *live))
    return b''.join([table] + [page for _, _, page in blocks])


@lru_cache(maxsize=64)
def read_tileset(tsx, content):
    root = ET.parse(tsx).getroot()
    asset = root.find('image').attrib['source'].split('Content/')[1]
    path = (content / asset).with_suffix('.xnb')
    data = path.read_bytes()
    offset = texture_offset(data)
    fmt, w, h, _, length = TEXTURE_HEADER.unpack_from(data, offset)
    if fmt != 0 or length != w * h * 4:
        raise ValueError(f'{path}: expected native RGBA8')
    columns = int(root.attrib['columns'])
    start = offset + TEXTURE_HEADER.size
    image = Image.frombytes('RGBA', (w, h), data[start:start + length])
    live = (tsx.parent.name == 'autotiles' and h // 96 > 1
            or any(path.parent.glob('*/' + path.name))
            or (int(root.get('tilewidth')), int(root.get('tileheight'))) != (TILE, TILE))
    return image, columns, int(root.attrib['tilecount']), live


def bake_map(path, content, priorities):
    root = ET.parse(path).getroot()
    w, h = int(root.get('width')), int(root.get('height'))
    if (int(root.get('tilewidth')), int(root.get('tileheight'))) != (TILE, TILE) or not (0 < w <= 1024 and 0 < h <= 1024):
        return None
    layers = []
    for layer in root.findall('layer'):
        data = layer.find('data')
        if data.get('encoding') != 'csv':
            return None
        gids = list(map(int, data.text.strip().split(',')))
        if len(gids) != w * h:
            raise ValueError(f'{path}: layer size mismatch')
        layers.append(gids)
    refs = root.findall('tileset')
    first = [int(ref.get('firstgid')) for ref in refs]
    tsx = [(path.parent / ref.get('source')).resolve() for ref in refs]
    tileset_id = int(root.find("properties/property[@name='tileset_id']").get('value'))
    priority = priorities[tileset_id]
    tiles = {0: None}
    for gid in set().union(*layers) - {0}:
        set_id = bisect_right(first, gid) - 1
        local = gid - first[set_id]
        # Same RPG Maker ID mapping as gamescript.TileLayer.rpgmaker_tile_id.
        tile_id = set_id * 48 + local
        if tile_id < len(priority) and priority[tile_id] != 0:
            tiles[gid] = None  # retained in the original per-row priority pass
            continue
        atlas, columns, count, live = read_tileset(tsx[set_id], content)
        x, y = (local % columns) * TILE, (local // columns) * TILE
        if set_id < 0 or local >= count or x + TILE > atlas.width or y + TILE > atlas.height:
            return None
        if live:
            tiles[gid] = LIVE
        else:
            tile = atlas.crop((x, y, x + TILE, y + TILE))
            tiles[gid] = tile if tile.getchannel('A').getbbox() else None
    stacks = list(zip(*layers))
    sprites = {stack: compose_cell(stack, tiles) for stack in set(stacks)}
    return bake_cells(w, h, [sprites[stack] for stack in stacks]) if stacks else None


def stage_maps(game, output):
    metadata = json.loads((game / 'gamedata/oneshot_tilesets.json').read_bytes())
    priorities = {entry['id']: entry['priorities'] for entry in metadata['tilesets']}
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent, prefix='.mapbg-') as temp:
        staged = Path(temp) / 'pages'
        staged.mkdir()
        count = 0
        for path in sorted((game / 'gamedata/maps').glob('map*.tmx')):
            pack = bake_map(path, game / 'content', priorities)
            if pack:
                (staged / path.with_suffix('.pbg').name).write_bytes(pack)
                count += 1
        backup = Path(temp) / 'previous'
        if output.exists():
            output.rename(backup)
        try:
            staged.rename(output)
        except OSError:
            if backup.exists():
                backup.rename(output)
            raise
    print(f'PSP ground backgrounds: {count} maps')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('game', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    stage_maps(args.game.resolve(), args.output.resolve())
