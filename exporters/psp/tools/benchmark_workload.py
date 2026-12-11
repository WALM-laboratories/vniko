#!/usr/bin/env python3
"""Inventory the shipped OneShot workload and summarize recorded PSP captures."""

import argparse
from collections import Counter
import csv
import hashlib
import json
from pathlib import Path
import re
import statistics
import struct
import sys
import time
import xml.etree.ElementTree as ET

from pack_cg_tiles import unpack_xnb

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "runtime"))
from report_perf import PerfError, load_capture, nearest_rank


MAP_NAME = re.compile(r"map(\d+)\.tmx$")
EFFECTS = {
    "pictures": {231, 232, 234, 235},
    "transfers": {201},
    "masks": {222},
    "routes": {209},
    "audio": {241, 242, 245, 246, 247, 248, 249, 250, 251},
    "dialogue": {101, 102, 103},
    "scripts": {355},
}
SCENES = (1, 2, 3, 4, 13, 60, 63, 91, 179, 188, 200, 226, 257)
PHASES = ("update_us", "draw_us", "sync_us", "vblank_us", "readback_us", "trim_us")


def scan_commands(direct, common):
    """Include each statically referenced common event once, even through cycles."""
    events = list(direct)
    seen = set()
    for command in events:
        params = command["parameters"]
        if command["code"] == 117 and params:
            event = int(params[0])
            if event not in seen:
                seen.add(event)
                events.extend(common[event])
    return events, len(seen)


def map_rows(game, repeats):
    gamedata = game / "gamedata"
    common = {event["id"]: event["list"] for event in json.loads(
        (gamedata / "oneshot_common_events.json").read_bytes())["common_events"]}
    names = {row["id"]: row["name"] for row in json.loads(
        (gamedata / "oneshot_map_names.json").read_bytes())["map_names"]}
    paths = [(int(match[1]), path) for path in (gamedata / "maps").glob("*.tmx")
             if (match := MAP_NAME.fullmatch(path.name))]
    for map_id, path in sorted(paths):
        events_path = path.with_name(f"events_map{map_id}.json")
        xml = path.read_text().replace('= "', '="')
        source = events_path.read_bytes()
        xml_us, json_us = [], []
        # Host-only warm parse timings. Preload the input to exclude disk and page cache.
        for _ in range(repeats):
            started = time.perf_counter_ns()
            tmx = ET.fromstring(xml)
            split = time.perf_counter_ns()
            events = json.loads(source)["events"]
            done = time.perf_counter_ns()
            xml_us.append((split - started) / 1000)
            json_us.append((done - split) / 1000)
        pages = [page for event in events for page in event["pages"]]
        direct = [cmd for page in pages for cmd in page["list"]]
        expanded, common_count = scan_commands(direct, common)
        codes = Counter(command["code"] for command in expanded)
        pictures = {cmd["parameters"][1] for cmd in expanded if cmd["code"] == 231}
        width, height = (int(tmx.get(key)) for key in ("width", "height"))
        layers = tmx.findall("layer")
        if any(layer.find("data").get("encoding") != "csv" for layer in layers):
            raise ValueError(f"{path}: expected CSV tile layers")
        nonzero = sum(int(tile) != 0 for layer in layers
                      for tile in layer.findtext("data").split(",") if tile.strip())
        yield {
            "map_id": map_id, "name": names.get(map_id, ""),
            "width": width, "height": height, "layers": len(layers),
            "nonzero_tiles": nonzero, "tilesets": len(tmx.findall("tileset")),
            "events": len(events), "pages": len(pages), "commands_direct": len(direct),
            "commands_with_common": len(expanded), "common_events": common_count,
            "map_input_bytes": path.stat().st_size + events_path.stat().st_size,
            "host_xml_median_us": round(statistics.median(xml_us)),
            "host_events_median_us": round(statistics.median(json_us)),
            **{name + "_commands": sum(codes[code] for code in group) for name, group in EFFECTS.items()},
            "picture_names": ";".join(sorted(pictures - {""})),
        }


def next_power_of_two(size):
    return 1 << (size - 1).bit_length()


def picture_rows(game, content, maps):
    references = Counter(name for row in maps for name in row["picture_names"].split(";") if name)
    for path in sorted((content / "pictures").rglob("*.xnb")):
        relative = path.relative_to(content)
        pixels, logical, stored = unpack_xnb(path.read_bytes())
        width, height = stored
        scale = max(stored)
        if scale > 512:
            width, height = max(1, width * 512 // scale), max(1, height * 512 // scale)
        rgba_bytes = max(4, next_power_of_two(width)) * next_power_of_two(height) * 4
        sidecar = path.with_suffix(".xnb.pt8")
        original = game / "content" / relative
        indexed_bytes = 0
        if sidecar.is_file():
            packed = sidecar.read_bytes()
            palette = [packed[i:i + 4] for i in range(4, 1028, 4)]
            magic = packed[:4]
            if magic == b"PT8Z":
                native, _, dimensions = unpack_xnb(original.read_bytes())
                if dimensions != (640, 480):
                    raise ValueError(f"{sidecar}: unexpected native zoom dimensions")
                indexed_bytes = (512 + 256) * 512 + 2 * 1024
            elif magic == b"PT8W":
                native = pixels
                indexed_bytes = max(16, next_power_of_two(width)) * next_power_of_two(height) + 1024
            else:
                raise ValueError(f"{sidecar}: unsupported indexed CG format")
            if b"".join(palette[i] for i in packed[1028:]) != native:
                raise ValueError(f"{sidecar}: does not round-trip to the XNB payload")
        yield {
            "path": relative.as_posix(), "referencing_maps": references[path.stem],
            "logical": f"{logical[0]}×{logical[1]}", "stored": f"{stored[0]}×{stored[1]}",
            "original_xnb_bytes": original.stat().st_size if original.is_file() else "",
            "psp_xnb_bytes": path.stat().st_size, "rgba_page_bytes": rgba_bytes,
            "t8_file_bytes": sidecar.stat().st_size if indexed_bytes else 0,
            "t8_page_bytes": indexed_bytes,
        }


def capture_rows(root):
    for path in sorted(root.rglob("*.csv")):
        with path.open() as file:
            if file.readline().strip() != "# oneshot-psp-perf":
                continue
        capture = load_capture(path)
        meta = capture.meta
        intervals = capture.intervals()
        phases = {name: max(row.get(name, 0) for row in capture.frames) for name in PHASES}
        trace = path.with_name(path.name.replace("perf-", "trace-", 1)).with_suffix(".json")
        longest_slices = {}
        dropped = ""
        if trace != path.with_suffix(".json") and trace.is_file():
            document = json.loads(trace.read_bytes())
            dropped = document.get("metadata", {}).get("droppedSlices", "")
            for event in document["traceEvents"]:
                if event.get("ph") == "X" and event["name"] != "Frame":
                    name = event["name"]
                    longest_slices[name] = max(longest_slices.get(name, 0), event["dur"])
        yield {
            "capture": path.relative_to(root).as_posix(), "scene": meta["scene"], "mode": meta["mode"],
            "map_id": int(meta["map_id"]), "frames": len(intervals),
            "cpu_mhz": meta.get("actual_cpu_mhz", ""), "bus_mhz": meta.get("actual_bus_mhz", ""),
            "ark_ram": meta.get("ark_extra_ram", ""), "median_us": int(statistics.median(intervals)),
            "p95_us": nearest_rank(intervals, 95), "p99_us": nearest_rank(intervals, 99),
            "max_us": max(intervals), "over_50ms": sum(value > 50000 for value in intervals),
            "gc_max_ms": meta.get("gc_max_ms", ""), "audio_overruns": meta.get("audio_overruns", ""),
            "texture_ram_high": meta.get("stat.texture_ram_bytes_high", ""),
            "edram_high": meta.get("stat.edram_high", ""), "dropped_slices": dropped,
            **{f"max_{name}": int(value) for name, value in phases.items()},
            "longest_trace_slices": "; ".join(f"{key}={value}µs" for key, value in
                                              sorted(longest_slices.items(), key=lambda item: -item[1])[:5]),
        }


def write_rows(path, rows):
    if not rows:
        return
    with path.open("w", newline="") as file:
        writer = csv.DictWriter(file, rows[0])
        writer.writeheader()
        writer.writerows(rows)


def table(rows, columns):
    header = "| " + " | ".join(title for title, _ in columns) + " |"
    rule = "| " + " | ".join("---" for _ in columns) + " |"
    values = ["| " + " | ".join(str(row[key]).replace("|", r"\|") for _, key in columns) + " |"
              for row in rows]
    return "\n".join([header, rule, *values])


def render(maps, pictures, captures, cso, repeats):
    with cso.open("rb") as file:
        magic, _, raw_bytes, block_size, version, _ = struct.unpack("<4sIQIBB2x", file.read(24))
        if magic != b"CISO" or version != 1 or block_size != 2048:
            raise ValueError("expected a PSP CSO v1 with 2048-byte sectors")
        file.seek(0)
        digest = hashlib.file_digest(file, "sha256").hexdigest()
    packed = cso.stat().st_size
    text = [
        "# OneShot PSP: бенчмарк сценариев и ресурсов",
        "",
        f"CSO: `{cso.name}`, SHA‑256 `{digest}`. Размер: {packed:,} Б / {raw_bytes:,} Б "
        f"у ISO ({100 * packed / raw_bytes:.1f}%).",
        f"Обход: **{len(maps)} карт**, **{sum(row['pages'] for row in maps):,} страниц событий**, "
        f"**{sum(row['commands_direct'] for row in maps):,} прямых команд**, "
        f"**{len(pictures)} ресурсов `pictures/`**, **{len(captures)} записанных профилей**.",
        "",
        "Статический обход считает все ветви и страницы. Общие события учитываются один раз на карту; "
        "пустые/неактивные страницы не отбрасываются. Это объём данных и потенциальная нагрузка, "
        "а не число команд за кадр. Размеры текстур оценивают страницы GE, без состояния игры, GC и EDRAM.",
        f"`maps.csv` также содержит медиану {repeats} разборов TMX и JSON на компьютере из RAM. "
        "Это Python-замер структуры данных, его нельзя подставлять в бюджет кадра PSP.",
        "", "## Сцены для сравнения", "",
    ]
    columns = [
        ("Карта", "map_id"), ("Имя в игре", "name"), ("Вход карты, Б", "map_input_bytes"),
        ("События", "events"),
        ("Непустые тайлы", "nonzero_tiles"), ("Свои команды", "commands_direct"),
        ("С общими событиями", "commands_with_common"), ("Картинки / эффекты", "pictures_commands"),
        ("Маски", "masks_commands"), ("Звуковые команды", "audio_commands"),
    ]
    text.append(table([row for row in maps if row["map_id"] in SCENES], columns))
    for label, key in (("объём чтения TMX + events", "map_input_bytes"),
                       ("число событий", "events"), ("размер сценария", "commands_with_common")):
        text.extend(["", f"### Топ-8: {label}", "",
                     table(sorted(maps, key=lambda row: -row[key])[:8], columns)])
    text.extend(["", "### Разбор данных на компьютере, отдельно от PSP", "",
                 table(sorted(maps, key=lambda row: -row["host_events_median_us"])[:8],
                       [("Карта", "map_id"), ("События", "events"),
                        ("Объём чтения, Б", "map_input_bytes"), ("TMX, мкс", "host_xml_median_us"),
                        ("JSON, мкс", "host_events_median_us")])])
    art = [row for row in pictures if any(token in row["path"] for token in
                                         ("cg_wake", "cg_niko_in_bed_zoom", "cg_door", "cg_lightbulb"))]
    text.extend(["", "## Арты пробуждения, двери и лампочки", "",
                 table(art, [("Ресурс", "path"), ("Логические px", "logical"), ("Хранимые px", "stored"),
                             ("XNB, Б", "psp_xnb_bytes"), ("RGBA в RAM, Б", "rgba_page_bytes"),
                             ("T8-файл, Б", "t8_file_bytes"), ("T8 в RAM, Б", "t8_page_bytes")]),
                 "", "## Наибольшие паузы из существующих профилей PSP", "",
                 "Таблица не объединяет несовместимые прогоны: разные маршруты, версии и носители "
                 "остаются отдельными строками. Колонка карты — метка конца захвата, не место каждого кадра.",
                 "", table(sorted(captures, key=lambda row: -row["max_us"])[:16],
                           [("Профиль", "capture"), ("Режим", "mode"), ("Кадров", "frames"),
                            ("Медиана, мкс", "median_us"), ("p95, мкс", "p95_us"),
                            ("p99, мкс", "p99_us"), ("Макс., мкс", "max_us"),
                            ("GC, мс", "gc_max_ms"), ("Потери трейса", "dropped_slices")]),
                 "", "Полные таблицы: [карты](maps.csv), [ресурсы](pictures.csv), "
                 "[записанные профили](captures.csv).", ""])
    return "\n".join(text)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for arg in ("game", "content", "cso", "captures", "out"):
        parser.add_argument(f"--{arg}", type=Path, required=True)
    parser.add_argument("--repeats", type=int, default=5, help="host warm parsing repetitions per map")
    args = parser.parse_args()
    if args.repeats < 1:
        parser.error("--repeats must be at least one")
    try:
        maps = list(map_rows(args.game, args.repeats))
        pictures = list(picture_rows(args.game, args.content, maps))
        captures = list(capture_rows(args.captures))
        if not maps or not pictures or not captures:
            raise ValueError("expected map data, pictures and at least one recorded PSP capture")
        report = render(maps, pictures, captures, args.cso, args.repeats)
        args.out.mkdir(parents=True, exist_ok=True)
        for name, rows in (("maps", maps), ("pictures", pictures), ("captures", captures)):
            write_rows(args.out / f"{name}.csv", rows)
        (args.out / "README.md").write_text(report)
    except (OSError, ValueError, KeyError, ET.ParseError, PerfError, struct.error) as error:
        parser.exit(1, f"benchmark: {error}\n")
    print(args.out / "README.md")


if __name__ == "__main__":
    main()
