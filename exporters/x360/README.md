# X360 exporter (stub)

Target hardware: Xbox 360 (Xenon PPC tri-core, 512MB unified, ATI Xenos
GPU). Rendering via XNA/Direct3D9-level API through the XDK; audio via
XAudio2.

## Status
Spec stub only. No code yet.

## Wiring plan (deferred until X360 XDK is available)
- Renderer: D3D9-level XNA graphics device; core Renderer interface maps
  to `DrawUserPrimitives` quads for tiles (same pairing as Linux but with
  Xenos vertex/pixel pipeline). 4K texture pages for tile atlases.
- Build: V emits C -> `cl.exe`/XDK linker via `vcxproj`; target
  `xbox_360` config. V 0.5.2 has no PPC backend; V->C + XDK compiler.
- FS: `XContent`/DVD IO (`XboxFileIO`); `core.Fs` adapter.
- Input: XInput gamepad (gamedata already ships `glyph_map_xbox.json` /
  `button_glyph_map_xbox.json` for glyph mapping).
- Note: OneShip ships shaders/effects? Start with fixed-function fallback.

## Blockers
- X360 XDK not in this environment (license + Windows-only toolchain).
- PPC codegen quality from V-generated C needs a smoke test once XDK is
  reachable.