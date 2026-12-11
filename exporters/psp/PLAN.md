# First PSP EBOOT Implementation Plan

> **For agentic workers:** Use the executing-plans skill to run these steps.

**Goal:** Build and run a PSP-3000 EBOOT that verifies expanded memory and a GPU-rendered offscreen frame.

**Architecture:** A small reusable PSP GU compositor owns EDRAM framebuffers. A native test renders into one buffer, reads back its pixels, then samples it into the 480×272 display buffer. This proves the graphics path before connecting it to the V exporter.

**Tech stack:** PSPDEV v20261101, PSPSDK, GNU Make, PPSSPP 1.20.4.

**Spec:** [`DESIGN.md`](DESIGN.md), first graphics and memory milestone.

## Constraints

- Change files only in `vostaker/exporters/psp/`.
- Request `MEMSIZE=1` in the EBOOT. Test on `PSP-2000/3000`.
- Keep frame dimensions within PSP GE limits. Preserve 4:3 inside 480×272.
- Record measured emulator results; physical hardware remains unverified.

## Tasks

### 1. Package the test EBOOT and verify memory

- [x] Add the standalone `Makefile` with `PSPDEV`, `BUILD` and `probe`
  targets, generating `probe/EBOOT.PBP`.
- [x] Add `tests/composition.c`. Log free user memory before initializing
  graphics, require over 32 MiB available, and write a distinct failure
  message for PSP-1000 mode. Use `composition.log` next to EBOOT.
- [x] Build with `make -C vostaker/exporters/psp probe` and start EBOOT
  in PPSSPP. Verify the memory result in both emulator model modes.

### 2. Verify offscreen graphics

- [x] In the probe, assert that an untouched screen buffer keeps its
  sentinel while a target buffer receives a GPU clear and a blended
  rectangle. Read the finished target after GPU synchronization.
- [x] Add `compositor.c` and `compositor.h`. Allocate display buffers at
  512-pixel stride, expose begin/finish, target selection, draw, and
  synchronized readback operations; render into a 360×270 game area
  centered in the 480×272 display.
- [x] Verify the display contains the sampled target and black bars.
  Verify a second frame can clear and reuse the same target without
  changing a separately captured frame. Report `PASS` in the probe log.

### 3. Verify texture paging with a real XNB atlas

- [x] Add a `probe-assets` target using the Linux exporter's unchanged
  XNB decoder at build time to produce `build/probe/start.rgba`.
- [x] Test a crop spanning rows 510–513 of the original 128×600 atlas.
  Each RGB pixel read back from the PSP GE must match its source.
- [x] Upload RGBA textures as aligned power-of-two pages and draw a
  source crop as intersecting pages with their original destination offsets.
- [x] Verify the horizontal page boundary with a one-pixel final page
  and a 2,000-draw frame that crosses the GU command list capacity.

## Map preview milestone

- [x] Add `tests/verify_preview.py` to verify `map2` dimensions, tiles,
  GE output, controller input and clean exit from the PSP log.
- [x] Generate C for Allegrex from `preview/main.v` and the unchanged
  Linux XNB decoder. Adapt the generated C and the bundled Boehm GC in
  the PSP build directory. Use the unchanged `core.parse_tmx` and
  `gamescript.TileSet.source_rect` on the target.
- [x] Build `build/preview/EBOOT.PBP` with `MEMSIZE=1`. Load the original
  map2 TMX, TSX, events and XNB relative to the EBOOT. Draw visible tiles
  with the GU compositor at 360×270 inside the 480×272 display. Pan with
  the PSP directional buttons or analog stick; exit with Start.
- [x] In PPSSPP `PSP-2000/3000`, check the original map, send D-pad Right,
  analog Down and Start, verify the log and the image, and repeat without `game/`
  to verify the missing-data diagnostic. Retest `probe-assets`.

### Follow-on: connect the Linux exporter entry point

Follow-on milestones in [`DESIGN.md`](DESIGN.md): build the current V
sources against the PSP adapter, route texture paging and render-target
operations, map PSP input, attach streaming sound and profile storage,
then verify the complete TWM and game entry path with original assets.

### PSP texture preparation

- [x] Stage the content tree during `make psp`. Reduce large RGBA XNB
  textures with Pillow, retain a texture's original dimensions, and keep
  SpriteFont atlases and transition masks intact.
- [x] Use the prepared pixel dimensions for uploads and CPU sampling, and
  keep the original coordinates for tile, sprite and UI layout.
- [x] Package the staged tree into CSO using breadth-first ISO9660 path
  tables, matching the ordering verified on the PSP-3000.
- [x] Mix the game's Ogg Vorbis music and WAV effects in a dedicated PSP
  audio thread through libvorbisfile, with separate song/ambient/jingle/effect
  voices, gain, pitch, pause and looping. Decoding runs ~190 ms ahead of the
  output so UMD reads never interrupt playback.
- [x] Wrap the XMB menu loop in a 128 kbit/s ATRAC3+ stream (WAVE_FORMAT_
  EXTENSIBLE, Sony GUID) with a whole-file `smpl` chunk, under the 500 KB and
  25 second limits of the SND0 slot.
- [x] Composite the TWM splash into a texture once and reveal it through
  the GE alpha test instead of recomputing every pixel each frame.
- [x] Scale the TWM OS/hint text and the small print role so glyphs stay
  legible after the 640×480 to 480×272 downscale.
- [ ] Boot the resulting CSO on a PSP-3000 and verify the WME desktop and
  the first playable map.
