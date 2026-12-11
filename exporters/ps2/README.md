# PS2 exporter (stub)

Target hardware: Sony PlayStation 2 (Emotion Engine MIPS R5900, 32MB RAM,
GIF/VIF/GS for rendering, SPU2 for audio). Rendering goes through the
Graphics Synthesizer (GS) via the PS2SDK (ps2dev/ps2sdk), **not** SDL.

## Status
Spec stub only. No code yet.

## Wiring plan (deferred until PS2SDK is installed)
- Renderer: GS via `libgs` / `libdma` packet paths; tiles drawn as sprite
  primitives through the GIF. 16x16 RPG tiles map well to 256x256 palettes
  of 8-bit indexed textures -> upload as GS 8-bit texture pages.
- Memory: 32MB is tight; `TilesetDef` + `Tilemap` stay in core (V -> C),
  but texture atlas must be streamed per-room, not all at once.
- Build: V emits C, then `ee-gcc` (PS2SDK cross-compiler) compiles+links.
  Add `exporters/ps2/Makefile` with `CC=ee-gcc`, `-DPS2`, V backend `-b
  native -os linux` -> C, then cross-compile the generated .c.
- Input: `libpad`. Audio: `libspu2` / `libwav`. FS: host `ioprp.irx` /
  CDFS for disc reads; `core.Fs` implemented against `fileXio`.

## Blockers
- PS2SDK not present in this environment. Install `ps2dev` on the build
  host before writing real code.
- V 0.5.2 has no MIPS backend; we rely on V->C + ee-gcc. Confirm ee-gcc
  accepts the generated C (strict `-cstrict` pass may be needed).