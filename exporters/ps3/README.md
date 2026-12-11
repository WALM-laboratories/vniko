# PS3 exporter (stub)

Target hardware: Sony PlayStation 3 (Cell BE: PPE + 6 SPEs, 256MB XDR +
256MB GDDR3, RSX Reality Synthesizer for rendering). Rendering via RSX /
PSGL (Cg), audio via libaudio.

## Status
Spec stub only. No code yet.

## Wiring plan (deferred until PS3 SDK is available)
- Renderer: PSGL (OpenGL ES 1.x-ish) surface; core Renderer interface
  maps to RSX draws. Tiles as textured quads; 16x16 tiles fit 32-bit
  limited RSX with pre-baked lightmaps (gamedata already has `lightmaps/*`).
- Concurrency: map/tile decode can run on an SPE via `sys_spu` if
  profiling demands; start single-threaded on PPE.
- Build: V emits C -> `ppu-gcc` (PS3 SDK cross-toolchain) compiles+links
  against `PSGL`, `libaudio`.
- FS: `cellFs` for disc/host reads; `core.Fs` adapter.
- Input: `cellPad`.

## Blockers
- PS3 SDK (proDG / Sony toolchain) not in this environment.
- RSX VRAM budget (256MB shared) needs an atlas budget per room; defer
  exact numbers until real map data is measured.