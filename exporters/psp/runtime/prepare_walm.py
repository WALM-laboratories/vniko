#!/usr/bin/env python3
"""Pre-decode the animated WebP WALM intro for the PSP.

The Linux exporter decodes game/content/intro/walm.webp with libwebpdemux at
runtime. PSPDEV has no WebP decoder and the CPU cannot decode 1920x1080
frames at 60 fps, so this build step downsamples each frame to the PSP screen
and stores it as a 1-bit mask plus a per-frame brightness (the intro is white
text on black, including its end fade). Frames that repeat are stored once.

Output layout (little endian):
    char magic[4] = "PWML"
    u32 width, u32 height
    u32 frame_count, u32 unique_count, u32 mask_stride
    u16 timeline[frame_count]      index into the unique masks
    u16 durations[frame_count]     display time in milliseconds
    u8  alpha[frame_count]         global brightness (the fade)
    pad to 4 bytes
    u32 mask_offsets[unique_count] absolute file offsets
    masks: mask_stride bytes each, row major, MSB first
"""

import struct
import sys
import wave
from pathlib import Path

from PIL import Image

WIDTH = 480
HEIGHT = 272
THRESHOLD = 8


def webp_durations(path):
    data = path.read_bytes()
    if len(data) < 12 or data[:4] != b"RIFF" or data[8:12] != b"WEBP":
        return []
    durations = []
    pos = 12
    while pos + 8 <= len(data):
        tag = data[pos:pos + 4]
        size = int.from_bytes(data[pos + 4:pos + 8], "little")
        if tag == b"ANMF" and pos + 8 + 15 <= len(data):
            durations.append(int.from_bytes(data[pos + 20:pos + 23], "little"))
        pos += 8 + size + (size & 1)
    return durations


def pack_mask(image):
    row_bytes = (WIDTH + 7) // 8
    pixels = image.load()
    packed = bytearray(row_bytes * HEIGHT)
    pos = 0
    for y in range(HEIGHT):
        for byte in range(row_bytes):
            value = 0
            for bit in range(8):
                x = byte * 8 + bit
                if x < WIDTH and pixels[x, y]:
                    value |= 0x80 >> bit
            packed[pos] = value
            pos += 1
    return bytes(packed)


def main(source, destination):
    source = Path(source)
    destination = Path(destination)
    animation = Image.open(source)
    frame_count = getattr(animation, "n_frames", 1)
    durations = webp_durations(source)
    if len(durations) != frame_count:
        durations = [17] * frame_count

    resize = getattr(Image, "Resampling", Image).BILINEAR
    masks = []
    seen = {}
    timeline = []
    alphas = []
    for index in range(frame_count):
        animation.seek(index)
        gray = animation.convert("L").resize((WIDTH, HEIGHT), resize)
        histogram = gray.histogram()
        alpha = 255
        while alpha > 0 and histogram[alpha] == 0:
            alpha -= 1
        alphas.append(alpha)
        mask = pack_mask(gray.point(lambda value: 255 if value >= THRESHOLD else 0))
        unique = seen.get(mask)
        if unique is None:
            unique = len(masks)
            seen[mask] = unique
            masks.append(mask)
        timeline.append(unique)

    mask_stride = (WIDTH + 7) // 8 * HEIGHT
    header_size = 6 * 4
    timeline_size = frame_count * 2
    durations_size = frame_count * 2
    alpha_size = frame_count
    offsets_start = header_size + timeline_size + durations_size + alpha_size
    offsets_start = (offsets_start + 3) & ~3
    masks_start = offsets_start + len(masks) * 4
    masks_start = (masks_start + 3) & ~3

    output = bytearray()
    output += struct.pack("<4sIIIII", b"PWML", WIDTH, HEIGHT, frame_count,
                          len(masks), mask_stride)
    output += struct.pack("<%dH" % frame_count, *timeline)
    output += struct.pack("<%dH" % frame_count, *durations)
    output += bytes(alphas)
    output += b"\0" * (offsets_start - len(output))
    for index in range(len(masks)):
        output += struct.pack("<I", masks_start + index * mask_stride)
    output += b"\0" * (masks_start - len(output))
    for mask in masks:
        output += mask

    destination.write_bytes(output)
    print("walm: %d frames, %d masks, %d bytes, %d ms" %
          (frame_count, len(masks), len(output), sum(durations)))


def prepare_audio(source, destination):
    with wave.open(source, "rb") as wav:
        if (wav.getnchannels(), wav.getsampwidth(), wav.getframerate()) != (2, 2, 48000):
            raise ValueError("WALM audio must be 48 kHz stereo PCM16")
        frames = wav.getnframes()
        samples = wav.readframes(frames)
    if frames == 0 or len(samples) != frames * 4:
        raise ValueError("WALM audio is empty or truncated")
    Path(destination).write_bytes(samples)


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "--audio":
        prepare_audio(sys.argv[2], sys.argv[3])
    elif len(sys.argv) == 3:
        main(sys.argv[1], sys.argv[2])
    else:
        raise SystemExit("usage: prepare_walm.py <walm.webp> <walm.bin>\n"
                         "       prepare_walm.py --audio <walm.wav> <walm.pcm>")
