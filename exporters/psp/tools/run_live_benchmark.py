#!/usr/bin/env python3
"""Run the PSP benchmark CSO in PPSSPP, or summarize pulled PSP results."""

import argparse
import csv
import json
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "runtime"))
from report_perf import PerfError, load_capture, nearest_rank


def emulate(cso, output, timeout, model, stall_timeout=45):
    with tempfile.TemporaryDirectory(prefix="oneshot-live-") as tmp:
        sandbox = Path(tmp)
        env = dict(os.environ, HOME=str(sandbox / "home"), XDG_CONFIG_HOME=str(sandbox / "config"),
                   XDG_DATA_HOME=str(sandbox / "data"), XDG_CACHE_HOME=str(sandbox / "cache"))
        system = sandbox / "config/ppsspp/PSP/SYSTEM"
        system.mkdir(parents=True)
        (sandbox / "home").mkdir()
        (system / "ppsspp.ini").write_text(f"""[General]
FirstRun = False
RunCount = 1
[Graphics]
Backend = 0
InternalResolution = 1
FrameSkip = 0
AutoFrameSkip = False
HardwareTransform = True
[SystemParam]
PSPModel = {0 if model == '1000' else 1}
CPUSpeed = 333
[Sound]
Enable = True
""")
        log_path = output / "ppsspp.log"
        command = [os.environ.get("PPSSPP", "ppsspp"), "--graphics=gles", "--escape-exit",
                   f"--log={log_path}", str(cso.resolve())]
        guest = None
        guest_text = ""
        failure = None
        last_progress = time.monotonic()
        deadline = last_progress + timeout
        console = output / "ppsspp-stdout.log"
        with console.open("w") as log, console.open(errors="replace") as reader:
            process = subprocess.Popen(command, env=env, stdout=log, stderr=subprocess.STDOUT)
            try:
                while True:
                    if guest is None:
                        guest = next(sandbox.glob("*/ppsspp/PSP/SAVEDATA/OSHTBENCH/boot.log"), None)
                    now = time.monotonic()
                    if guest:
                        text = guest.read_text(errors="replace")
                        if text != guest_text:
                            guest_text = text
                            last_progress = now
                        error = re.search(r"^WME: .*|^boot: exit status=(?!0\s*$).+", text, re.M)
                        if error:
                            failure = error.group()
                            break
                        if "boot: exit status=0" in text:
                            break
                    fatal = next((line.strip() for line in reader if "Stopping emulation" in line), None)
                    if fatal:
                        failure = fatal
                        break
                    status = process.poll()
                    if status is not None:
                        failure = f"PPSSPP exited with status {status} before the guest completed"
                        break
                    if now >= deadline:
                        failure = f"run exceeded {timeout} seconds"
                        break
                    if now - last_progress >= stall_timeout:
                        failure = f"no guest progress for {stall_timeout} seconds"
                        break
                    time.sleep(0.25)
            finally:
                if process.poll() is None:
                    process.terminate()
                    try:
                        process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        process.kill()
                        process.wait()
                if guest:
                    for path in guest.parent.iterdir():
                        if path.name == "boot.log" or path.suffix in (".csv", ".json"):
                            shutil.copyfile(path, output / path.name)
        if failure:
            scenes = re.findall(r"^bench: begin .+$", guest_text, re.M)
            checkpoint = f"; last checkpoint: {scenes[-1]}" if scenes else ""
            raise ValueError(f"{failure}{checkpoint}; logs: {output}")


def summarize(folder, platform):
    log = (folder / "boot.log").read_text(errors="replace")
    suite = re.search(r"^bench: suite=(\d+) scenes=(\d+)$", log, re.M)
    if not suite or "bench: complete" not in log or "boot: exit status=0" not in log:
        raise ValueError(f"{folder / 'boot.log'}: no completed benchmark route")
    scenes = re.findall(r"^bench: end (\d+) (\w+) frames=(\d+) map=(\d+)$", log, re.M)
    count = int(suite[2])
    if [int(scene[0]) for scene in scenes] != list(range(count)):
        raise ValueError("benchmark scene indices are incomplete or duplicated")
    captures = sorted(folder.glob("perf-*.csv"))
    if len(captures) != count:
        raise ValueError(f"expected {count} CSV captures, got {len(captures)}")
    maploads = {name: int(us) for name, us in re.findall(
        r"^bench: mapload (\w+) map=\d+ us=(\d+)$", log, re.M)}
    rows = []
    for (index, scene, frames, map_id), path in zip(scenes, captures, strict=True):
        if int(path.name.split("-")[1]) != int(index):
            raise ValueError(f"unexpected capture index for {path.name}")
        capture = load_capture(path)
        intervals = capture.intervals()
        trace = next(folder.glob(f"trace-{int(index):03d}-*.json"), None)
        dropped = json.loads(trace.read_bytes()).get("metadata", {}).get("droppedSlices", "") if trace else ""
        rows.append({
            "scene": scene, "map_id": int(map_id), "route_frames": int(frames),
            "samples": len(intervals), "median_ms": round(statistics.median(intervals) / 1000, 3),
            "p95_ms": nearest_rank(intervals, 95) / 1000, "p99_ms": nearest_rank(intervals, 99) / 1000,
            "max_ms": max(intervals) / 1000, "over_50ms": sum(value > 50000 for value in intervals),
            "gc_max_ms": capture.meta.get("gc_max_ms", ""),
            "texture_ram_high": capture.meta.get("stat.texture_ram_bytes_high", ""),
            "edram_high": capture.meta.get("stat.edram_high", ""),
            "audio_errors": capture.meta.get("audio_errors", ""),
            "audio_overruns": capture.meta.get("audio_overruns", ""),
            "mapload_ms": maploads[scene] / 1000 if scene in maploads else "",
            "dropped_trace_slices": dropped,
            "capture": path.name, "trace": trace.name if trace else "",
        })
    with (folder / "summary.csv").open("w", newline="") as file:
        writer = csv.DictWriter(file, rows[0])
        writer.writeheader()
        writer.writerows(rows)
    lines = [
        f"# Живой бенчмарк OneShot PSP — {platform}", "",
        "Времена — из гостевого профайлера. PPSSPP используется для проверки маршрута; "
        "его FPS, RAM и задержки не заменяют измерения PSP.", "",
        "| Сценарий | Карта в конце | Кадры | Медиана, мс | p95, мс | p99, мс | Макс., мс |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for row in rows:
        lines.append("| {scene} | {map_id} | {route_frames} | {median_ms} | {p95_ms} | "
                     "{p99_ms} | {max_ms} |".format(**row))
    lines.extend(["", "[Лог](boot.log) · [CSV с RAM, GC и аудио](summary.csv)", ""])
    (folder / "README.md").write_text("\n".join(lines))
    print(f"{platform}: {len(rows)} scenes, {sum(row['route_frames'] for row in rows)} frames; "
          f"{folder / 'README.md'}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--cso", type=Path)
    source.add_argument("--from-psp", type=Path, help="directory with copied OSHTBENCH log and CSV files")
    parser.add_argument("--output", type=Path, help="new directory for PPSSPP artifacts")
    parser.add_argument("--timeout", type=int, default=210)
    parser.add_argument("--stall-timeout", type=int, default=45,
                        help="stop PPSSPP after this many seconds without new guest log output")
    parser.add_argument("--model", choices=("1000", "3000"), default="3000")
    args = parser.parse_args()
    try:
        if args.cso:
            if not args.output or min(args.timeout, args.stall_timeout) < 1:
                parser.error("--cso requires --output and positive timeouts")
            args.output.mkdir(parents=True, exist_ok=False)
            emulate(args.cso, args.output, args.timeout, args.model, args.stall_timeout)
            summarize(args.output, f"PPSSPP PSP-{args.model}")
        else:
            summarize(args.from_psp, "аппаратная PSP")
    except (OSError, ValueError, PerfError) as error:
        parser.exit(1, f"live benchmark: {error}\n")


if __name__ == "__main__":
    main()
