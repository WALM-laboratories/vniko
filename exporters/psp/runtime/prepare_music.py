#!/usr/bin/env python3
"""Prepare PSP Media Engine streams while keeping the original game's Oggs."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import struct
import subprocess
import tempfile


def encode(source, destination, ffmpeg):
    with tempfile.TemporaryDirectory(dir=destination.parent) as temp:
        pcm = Path(temp) / "track.pcm"
        stream = Path(temp) / "track.pspm"
        subprocess.run(
            [ffmpeg, "-nostdin", "-v", "error", "-i", source,
             "-ar", "44100", "-ac", "2", "-f", "s16le", pcm],
            check=True,
        )
        samples = pcm.stat().st_size // 4
        if not 0 < samples <= 0xFFFFFFFF:
            raise ValueError(f"{source}: invalid PCM frame count: {samples}")
        with stream.open("wb") as out:
            out.write(struct.pack("<4sI", b"PSM1", samples))
            out.flush()
            subprocess.run(
                [ffmpeg, "-nostdin", "-v", "error", "-f", "s16le", "-ar", "44100",
                 "-ac", "2", "-i", pcm, "-c:a", "libmp3lame", "-b:a", "192k",
                 "-write_xing", "0", "-id3v2_version", "0", "-f", "mp3", "-"],
                stdout=out, check=True,
            )
        stream.replace(destination)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    args = parser.parse_args()
    tracks = sorted(args.source.glob("*.ogg"))
    if not tracks:
        parser.error(f"no Ogg tracks in {args.source}")
    args.destination.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=args.destination.parent) as temp:
        staged = Path(temp)
        with ThreadPoolExecutor(max_workers=4) as pool:
            jobs = [pool.submit(encode, track, staged / (track.stem + ".pspm"), args.ffmpeg)
                    for track in tracks]
            for job in jobs:
                job.result()
        for path in staged.glob("*.pspm"):
            path.replace(args.destination / path.name)
    expected = {track.stem + ".pspm" for track in tracks}
    for path in args.destination.glob("*.pspm"):
        if path.name not in expected:
            path.unlink()
    print(f"PSP Media Engine: staged {len(tracks)} tracks")


if __name__ == "__main__":
    main()
