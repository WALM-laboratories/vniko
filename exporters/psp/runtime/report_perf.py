#!/usr/bin/env python3
"""Read OneShot PSP profiler CSVs and produce comparable scene reports.

The profiler writes one CSV per capture under
``ms0:/PSP/OneShot/perf-NNN-scene.csv`` in a native release profile. This tool never edits the
inputs; it groups captures by ``(scene, mode, map_id)`` across runs, reports
nearest-rank percentiles for the presented interval and compares a candidate
set with a baseline.

Only counters that exist in the capture are compared, so older CSVs keep
working when new columns are appended at the end.
"""

from __future__ import annotations

import argparse
import math
import statistics
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable, Sequence


class PerfError(Exception):
    """Raised for malformed or incomparable captures."""


REQUIRED_META = ("scene", "mode", "map_id")
REQUIRED_COLUMNS = ("interval_us",)
COUNTER_PREFIXES = ("stat.", "audio_")


@dataclass
class Capture:
    path: Path
    meta: dict[str, str]
    frames: list[dict[str, float]] = field(default_factory=list)

    @property
    def key(self) -> tuple[str, str, int]:
        return capture_key(self)

    def intervals(self) -> list[int]:
        return [int(round(frame["interval_us"])) for frame in self.frames]


@dataclass
class SceneStats:
    key: tuple[str, str, int]
    runs: int
    frames: int
    median_frame_us: float
    p95_frame_us: int
    p99_frame_us: int
    min_frame_us: int
    max_frame_us: int
    median_fps: float
    presented_fps: float
    frames_over_20ms: int
    frames_over_25ms: int
    frames_over_33ms: int
    frames_over_50ms: int
    counters: dict[str, float]


@dataclass
class Comparison:
    key: tuple[str, str, int]
    baseline_median_frame_us: float
    candidate_median_frame_us: float
    median_frame_delta_us: float
    baseline_median_fps: float
    candidate_median_fps: float
    counter_delta: dict[str, float]


def _parse_meta_line(line: str, path: Path) -> tuple[str, str]:
    body = line[1:].strip()
    if "=" not in body:
        raise PerfError(f"{path}: malformed metadata line: {line!r}")
    key, value = body.split("=", 1)
    return key.strip(), value.strip()


def load_capture(path: Path | str) -> Capture:
    path = Path(path)
    try:
        text = path.read_text()
    except OSError as error:
        raise PerfError(f"{path}: cannot read capture: {error}") from error

    meta: dict[str, str] = {}
    columns: list[str] | None = None
    frames: list[dict[str, float]] = []
    seen_header = False
    in_meta = True

    for number, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()
        if not line:
            continue
        if in_meta and line.startswith("#"):
            if "=" not in line:
                # Banner/comment lines such as "# oneshot-psp-perf".
                if line[1:].strip().lower() == "end":
                    in_meta = False
                continue
            key, value = _parse_meta_line(line, path)
            if key == "end":
                in_meta = False
            else:
                meta[key] = value
            continue
        if line.startswith("#"):
            continue
        if not seen_header:
            columns = [part.strip() for part in line.split(",")]
            missing = [name for name in REQUIRED_COLUMNS if name not in columns]
            if missing:
                raise PerfError(
                    f"{path}: missing required column(s): {', '.join(missing)}")
            seen_header = True
            continue
        if columns is None:
            continue
        values = line.split(",")
        if len(values) != len(columns):
            raise PerfError(
                f"{path}:{number}: expected {len(columns)} columns, got {len(values)}")
        row: dict[str, float] = {}
        for name, value in zip(columns, values):
            try:
                row[name] = float(value)
            except ValueError as error:
                raise PerfError(
                    f"{path}:{number}: non-numeric {name}={value!r}") from error
        frames.append(row)

    if not seen_header:
        raise PerfError(f"{path}: no frame table found")
    if not frames:
        raise PerfError(f"{path}: capture contains no frames")
    if meta.get("version") not in (None, "1"):
        raise PerfError(f"{path}: unsupported capture version {meta['version']!r}")
    missing_meta = [name for name in REQUIRED_META if name not in meta]
    if missing_meta:
        raise PerfError(
            f"{path}: missing metadata: {', '.join(missing_meta)}")
    try:
        int(meta["map_id"])
    except ValueError as error:
        raise PerfError(f"{path}: map_id is not an integer: {meta['map_id']!r}") from error

    return Capture(path=path, meta=meta, frames=frames)


def capture_key(capture: Capture) -> tuple[str, str, int]:
    return (capture.meta["scene"], capture.meta["mode"], int(capture.meta["map_id"]))


def nearest_rank(values: Sequence[int | float], percentile: float) -> int:
    """Nearest-rank percentile: rank = ceil(p/100 * N), clamped to 1..N."""
    if not values:
        raise PerfError("nearest_rank requires at least one value")
    if not 0 < percentile <= 100:
        raise PerfError(f"percentile out of range: {percentile}")
    ordered = sorted(values)
    rank = math.ceil(percentile / 100.0 * len(ordered))
    rank = min(max(rank, 1), len(ordered))
    return int(round(ordered[rank - 1]))


def _mean(values: Iterable[float]) -> float:
    values = list(values)
    if not values:
        return 0.0
    return statistics.fmean(values)


def _as_int_if_integral(value: float) -> int | float:
    return int(value) if float(value).is_integer() else value


def summarize(captures: Sequence[Capture]) -> dict[tuple[str, str, int], SceneStats]:
    if not captures:
        raise PerfError("no captures to summarize")

    groups: dict[tuple[str, str, int], list[Capture]] = {}
    for capture in captures:
        groups.setdefault(capture_key(capture), []).append(capture)

    counter_names = sorted(
        {key for capture in captures for key in capture.meta
         if key.startswith(COUNTER_PREFIXES)})

    summary: dict[tuple[str, str, int], SceneStats] = {}
    for key, runs in sorted(groups.items()):
        intervals = [value for capture in runs for value in capture.intervals()]
        if not intervals:
            raise PerfError(f"{key}: no frame intervals")
        counters: dict[str, float] = {}
        for name in counter_names:
            values = []
            for capture in runs:
                raw = capture.meta.get(name)
                if raw is None:
                    continue
                try:
                    values.append(float(raw))
                except ValueError:
                    continue
            if values:
                counters[name] = _mean(values)
        summary[key] = SceneStats(
            key=key,
            runs=len(runs),
            frames=len(intervals),
            median_frame_us=statistics.median(intervals),
            p95_frame_us=nearest_rank(intervals, 95),
            p99_frame_us=nearest_rank(intervals, 99),
            min_frame_us=min(intervals),
            max_frame_us=max(intervals),
            median_fps=statistics.median(1_000_000.0 / value for value in intervals),
            presented_fps=1_000_000.0 * len(intervals) / sum(intervals),
            frames_over_20ms=sum(1 for value in intervals if value > 20_000),
            frames_over_25ms=sum(1 for value in intervals if value > 25_000),
            frames_over_33ms=sum(1 for value in intervals if value > 33_000),
            frames_over_50ms=sum(1 for value in intervals if value > 50_000),
            counters=counters,
        )
    return summary


def compare(baseline: Sequence[Capture], candidate: Sequence[Capture]) -> list[Comparison]:
    if not baseline:
        raise PerfError("baseline capture set is empty")
    if not candidate:
        raise PerfError("candidate capture set is empty")
    base = summarize(baseline)
    cand = summarize(candidate)
    if set(base) != set(cand):
        only_base = sorted(set(base) - set(cand))
        only_cand = sorted(set(cand) - set(base))
        raise PerfError(
            "scene sets do not match: "
            f"baseline only={only_base} candidate only={only_cand}")

    rows: list[Comparison] = []
    for key in sorted(base):
        left, right = base[key], cand[key]
        names = set(left.counters) | set(right.counters)
        deltas = {
            name: _as_int_if_integral(right.counters.get(name, 0.0) -
                                      left.counters.get(name, 0.0))
            for name in sorted(names)
        }
        rows.append(Comparison(
            key=key,
            baseline_median_frame_us=left.median_frame_us,
            candidate_median_frame_us=right.median_frame_us,
            median_frame_delta_us=right.median_frame_us - left.median_frame_us,
            baseline_median_fps=left.median_fps,
            candidate_median_fps=right.median_fps,
            counter_delta=deltas,
        ))
    return rows


def _fmt(value: float | int) -> str:
    if isinstance(value, float):
        return f"{value:.1f}"
    return str(value)


def _over_budget(stats: SceneStats) -> str:
    count = stats.frames_over_25ms
    return f"{count}/{stats.frames} ({100 * count / stats.frames:.1f}%)"


def render_markdown(base: Sequence[Capture], cand: Sequence[Capture],
                    rows: Sequence[Comparison]) -> str:
    base_summary = summarize(base)
    cand_summary = summarize(cand)
    lines = ["# OneShot PSP performance comparison", ""]
    lines.append("| scene | mode | map | baseline median | candidate median | delta | "
                 "baseline p95 | candidate p95 | baseline p99 | candidate p99 | baseline FPS | candidate FPS |")
    lines.append("| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |")
    for row in rows:
        scene, mode, map_id = row.key
        left = base_summary[row.key]
        right = cand_summary[row.key]
        lines.append(
            f"| {scene} | {mode} | {map_id} | {_fmt(left.median_frame_us)} us | "
            f"{_fmt(right.median_frame_us)} us | {_fmt(row.median_frame_delta_us)} us | "
            f"{left.p95_frame_us} us | {right.p95_frame_us} us | "
            f"{left.p99_frame_us} us | {right.p99_frame_us} us | "
            f"{left.presented_fps:.2f} | {right.presented_fps:.2f} |")

    lines.extend(["", "## Slow frames", "",
                  "| scene | mode | map | >20 ms (base/cand) | baseline >25 ms | candidate >25 ms | >33 ms | >50 ms |",
                  "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |"])
    for row in rows:
        left = base_summary[row.key]
        right = cand_summary[row.key]
        lines.append(
            f"| {row.key[0]} | {row.key[1]} | {row.key[2]} | "
            f"{left.frames_over_20ms}/{right.frames_over_20ms} | "
            f"{_over_budget(left)} | {_over_budget(right)} | "
            f"{left.frames_over_33ms}/{right.frames_over_33ms} | "
            f"{left.frames_over_50ms}/{right.frames_over_50ms} |")

    counter_names = sorted({name for row in rows for name in row.counter_delta})
    if counter_names:
        lines.extend(["", "## Counter deltas (candidate - baseline)", "",
                      "| scene | mode | map | counter | delta |",
                      "| --- | --- | ---: | --- | ---: |"])
        for row in rows:
            for name in counter_names:
                if name in row.counter_delta:
                    lines.append(
                        f"| {row.key[0]} | {row.key[1]} | {row.key[2]} | {name} | "
                        f"{_fmt(row.counter_delta[name])} |")
    lines.append("")
    return "\n".join(lines)


def _collect(paths: Sequence[str | Path]) -> list[Capture]:
    captures: list[Capture] = []
    for raw in paths:
        path = Path(raw)
        if path.is_dir():
            files = sorted(path.glob("*.csv"))
            if not files:
                raise PerfError(f"{path}: directory contains no CSV captures")
            captures.extend(load_capture(item) for item in files)
        else:
            captures.append(load_capture(path))
    return captures


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog="Usage: report_perf.py BASELINE CANDIDATE [--output REPORT.md]")
    parser.add_argument("inputs", nargs="+",
                        help="baseline then candidate CSV file/directory")
    parser.add_argument("--candidate", nargs="+",
                        help="candidate CSV file/directory (alternative to the "
                             "second positional argument)")
    parser.add_argument("--output", help="write Markdown here instead of stdout")
    parser.add_argument("--single", action="store_true",
                        help="summarize one capture set instead of comparing")
    args = parser.parse_args(argv)

    if args.candidate:
        baseline_paths = args.inputs
        candidate_paths = args.candidate
    elif len(args.inputs) == 2:
        baseline_paths = [args.inputs[0]]
        candidate_paths = [args.inputs[1]]
    elif args.single and len(args.inputs) == 1:
        baseline_paths = args.inputs
        candidate_paths = []
    else:
        parser.error("provide BASELINE and CANDIDATE, or use --single with one set")

    try:
        base = _collect(baseline_paths)
        if args.single:
            summary = summarize(base)
            lines = ["| scene | mode | map | runs | frames | median us | p95 us | p99 us | FPS | >25 ms |",
                     "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
            for key, stats in sorted(summary.items()):
                lines.append(
                    f"| {key[0]} | {key[1]} | {key[2]} | {stats.runs} | {stats.frames} | "
                    f"{_fmt(stats.median_frame_us)} | {stats.p95_frame_us} | "
                    f"{stats.p99_frame_us} | {stats.presented_fps:.2f} | {_over_budget(stats)} |")
            text = "\n".join(lines) + "\n"
        else:
            cand = _collect(candidate_paths)
            rows = compare(base, cand)
            text = render_markdown(base, cand, rows)
    except PerfError as error:
        print(f"report_perf: {error}", file=sys.stderr)
        return 2

    if args.output:
        Path(args.output).write_text(text)
    else:
        sys.stdout.write(text)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
