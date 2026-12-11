# OneShot PSP Performance Design

## Intent

Bring OneShot WME on a physical PSP-3000 to stable, responsive 60 Hz gameplay in every mandatory steady-state scene below, with windowed OneShot free of sustained half-rate periods and multi-frame stalls. LocoRoco is a useful frame-pacing reference, not proof that identical content or rendering costs are possible.

The immediate purpose is to replace guesswork and PPSSPP-only impressions with repeatable measurements from the real console, then optimize the measured bottleneck one change at a time.

## Current architecture and findings

- The PSP exporter already uses a custom SDL shim over native PSP GU/GE; this is not a generic SDL2 PSP backend.
- `runtime/psp_render.c` already batches up to 256 quads by texture page, blend mode and filtering mode. Glyph-by-glyph batching is therefore not a new task.
- Every batched quad currently emits six `GU_TRIANGLES` vertices. Axis-aligned sprites can be evaluated as two-vertex `GU_SPRITES`, subject to visual and hardware tests.
- Solid rectangles flush the textured batch and issue their own draw. Render-target changes call `sceGuFinish()` and `sceGuSync()`; these synchronous points must be measured before and after redesign.
- Ordinary textures are paged RGBA8888 surfaces in main RAM. EDRAM contains two 16-bit screen buffers and 16-bit render targets; moving every texture into EDRAM would be incorrect.
- Two 512x272 RGB565 screen buffers reserve 557,056 bytes. Each 640x480 game/transition/glitch target (active 512x384) and the 480x272 desktop target currently reserve `512 * 512 * 2 = 524,288` bytes. Game + desktop + transition require 2,129,920 bytes including the screen buffers, exceeding 2 MiB. Test target lifetimes and fallback composition before experimenting with tighter storage; power-of-two sampling metadata alone does not make a short backing allocation safe.
- `sdl_psp.c` recomputes floating-point render mapping for every draw. Cache the transform without changing rounding first; consider fixed-point only if the residual cost justifies it.
- The core already culls sprites, caches prepared map layers and caches loaded map data. `resize_desktop()` also returns early when its size is unchanged. These mechanisms must not be duplicated or "fixed" again.
- `GamePerf` currently measures only `play_game()` update/draw/present-trim and excludes `GameClock.wait()`. It does not provide present-to-present intervals or cover boot, desktop/title and restart.
- The texture LRU clock currently advances on texture touches, not presented frames. Age-only eviction also lacks a byte cap and preflight check before a new allocation.
- The desktop cache currently includes nearly the entire TWM frame and resets only when the OneShot window ID changes. It can freeze taskbar, hover, tutorial, window, toast and effect output.
- `tests/composition.c` links `compositor.c`, not production `psp_render.c`/`sdl_psp.c`; it cannot validate renderer optimizations.
- The shaded cache's desktop 64 MiB/256-entry limits and logical `w*h*4` accounting are not safe PSP storage limits. Actual padded page bytes, source images, scratch buffers, GC heap and kernel free memory must be included.

## Goals

1. Produce repeatable physical-PSP reports containing frame-time percentiles, slow frames and renderer/loader/memory counters for named scenes.
2. Reach the measured display-vblank rate in every mandatory steady-state fullscreen and windowed scene at 333 MHz, without relying on PPSSPP speed or an overclock.
3. Eliminate sustained half-rate operation, recurring >50 ms steady-state frames and audible audio dropouts in those scenes.
4. Keep input, save behavior, tutorial layout, thin readable fonts, map sharpness, R-button cursor click and XMB audio unchanged.
5. Preserve a bootable `MEMSIZE=1` CSO and enforce measured byte budgets across map changes and long CG sequences.

## Non-goals and anti-goals

- No claim that PPSSPP can reproduce PSP EDRAM bandwidth or exact CPU timing.
- No rewrite of the game into a new native engine.
- No blanket texture-resolution reduction, dynamic resolution, frame skipping or logic-rate reduction to hide a regression.
- No assumption that fewer draw calls automatically means faster hardware execution.
- No asynchronous GE, threaded V code or compressed texture format without a correctness gate.
- No performance target based only on average FPS; frame pacing and worst recurring stalls matter.
- No excluding a difficult mandatory scene after seeing its result.

## Constraints

- Do not edit `vostaker/core`, `vostaker/exporters/linux_sdl2` or `vostaker/v_linux`.
- Product changes live under `vostaker/exporters/psp`; only root Makefile targets may be added outside it.
- `make psp` from `vostaker/` remains the release build and creates `exporters/psp/dist/ISO/OneShot-PSP.cso`.
- Target physical PSP-3000 with ARK-5 and `MEMSIZE=1`. PPSSPP at 1x is a functional/screenshot check, not a performance sign-off.
- Use 333 MHz CPU and 166 MHz bus for the hardware acceptance run. Verify actual CPU/bus clocks and record the requested PLL separately. Leave release clock policy unchanged unless a separate test justifies changing it; an overclock is not part of acceptance.
- Instrumented and release CSO files must be clearly distinguished.

## Approaches

### A. Reduce visual work until PPSSPP feels fast

Lower all targets, textures and effects. Rejected: it hides CPU/GE submission problems, damages text/maps and still does not prove physical-PSP frame pacing.

### B. Replace the exporter with a purpose-built native renderer/runtime

Potentially fastest in the distant future, but rejected for this plan: it risks game behavior, violates the unchanged-core/exporter boundary and prevents small measurable releases.

### C. Measure first, then optimize the existing native GU/GE path incrementally

Selected for this plan. Extend the existing `GamePerf`, add native counters and physical-device reports, then work through batch geometry, synchronization, coordinate math, cache invalidation, allocation/GC and storage formats in separate verified builds. This preserves the working port and allows every unsuccessful experiment to be discarded independently.

## Frame-time and acceptance contract

Measure all of these separately with a monotonic microsecond clock:

1. update CPU;
2. draw-submission CPU;
3. GE finish/sync and readback;
4. vblank wait;
5. texture trim/upload and GC;
6. `GameClock.wait()` frame limiter;
7. actual `present -> present` interval, recorded after buffer swap.

Hooks cover boot, desktop/title, game, restart and the WALM intro. The limiter is not counted as useful CPU work, but it remains visible in present-to-present pacing. Overlay drawing, CSV flushing and profiler start/stop reset the interval and are excluded from samples.

Measure the hardware vblank period `T` once per session using at least 600 consecutive vblank ticks in the probe, independent of whether the game presents. Count swaps and record vblank deltas at each swap. A 60-second steady-state run passes only when:

- presented count is at least 99% of `duration / T`;
- p95 present interval is at most `1.05*T` and p99 at most `1.75*T`;
- there is no run of five consecutive intervals at least `1.75*T` (the sustained half-rate check);
- there are zero intervals above 50 ms during steady-state measurement;
- there are no audio output errors, mixes exceeding the 46 ms output-buffer budget or audible dropouts.

All mandatory steady-state scenes must pass all three runs. Record finite effects (tutorial transitions, intro CG, mosaic and glitch) as three repetitions of the full effect, with loading separated from animation. Their animation must have no interval above 50 ms, no five consecutive intervals at or above `1.75*T`, no black/stale frames and no audio errors. Check that the mosaic completes all 40 authored ticks. Report cold and warm loading separately; the candidate's median loading time must stay within the timing non-inferiority margin.

Three 60-second runs are used to measure run-to-run noise, not to claim statistical significance. For an experiment's primary metric, improvement must exceed the baseline min-max spread. Every other timing metric has a non-inferiority margin equal to `max(2%, baseline min-max spread)`. Correctness and memory-safety fixes can be retained without a speed win.

## Mandatory scenes and fixtures

Store dedicated saves generated through the normal save serializer, plus a short manual route and expected state for each fixture. Do not depend on unreliable PPSSPP input injection or hand-edit opaque save data.

1. **TWM idle and cursor hover:** fresh completed tutorial profile; move across icon boundaries and back. This alone does not validate the windowed cache.
2. **OneShot title:** the same profile with OneShot open, once windowed and once maximized; exercise cursor and menu focus.
3. **Start/map2 after intro:** idle and walking, fullscreen and windowed; preserve a post-intro save.
4. **Dialogue/tutorial text:** map2 dialogue plus the real TWM tutorial fixture, checking OneShot and TWM text at 1x.
5. **Ordinary transitions:** map2 west door event 9 -> map3, then map3 east door event 1 -> map2; repeat ten round trips (20 transitions).
6. **Masked transition:** map63 `EV009` (event id 9), whose command 222 uses `mosaic`; use a dedicated pre-event save. Exercise capture/readback and all 40 authored ticks.
7. **Dense/animated map:** map200 after its autorun `init` starts `particles :fireflies` and `green_ambient`; idle and walk through the populated area.
8. **Niko artwork/CG:** map188 event 7 `intro` for `cg_niko_in_bed_zoom`/`cg_wake5`, then return to TWM; map2 retains the localized-intro variant check.
9. **Glitch A→B→A:** map91 `EV064` interaction invokes `GlitchPixelEffectWeak()`; use its dedicated pre-interaction save.
10. **Inventory/settings and soak:** open/close both menus, then repeat the map2/map3 route and map200 idle/walk during a 10-minute post-warm-up soak.

After the first warm cycle, the fifth return to the same scene may differ by at most 256 KiB of measured live/kernel memory and must have zero EDRAM growth. Any continuing monotonic growth is a failure even below that threshold.

## Implementation direction

1. **Profiler and baseline:** native monotonic timers, renderer counters, bounded preallocated frame storage/histograms, per-capture CSV output on Memory Stick, optional debug overlay, named scene controls and a separate `psp-profile` build. Record requested/actual frequencies, ARK memory mode supplied by the operator (never guessed from free RAM), kernel memory and external CSO SHA mapping.
2. **Resource budget and lifetime:** frame-based LRU; actual-byte accounting; preflight reserve before upload; a measured texture budget derived from the maximum warm working set plus maximum transient upload and a 2 MiB safety reserve, constrained by kernel free memory; current-frame and font assets pinned. Track `sceKernelMaxFreeMemSize`, GC collection count/time, `shade_sources`/scratch and emergency evictions. Steady-state emergency evictions must be zero.
3. **Production renderer probe:** link a new probe directly against `psp_render.c`, `sdl_psp.c` and their production allocation dependencies. Cover `GU_SPRITES`, solids/painter order, normal/add blending, active-height sampling, target hazards, readback, command-list exhaustion, pending update/destroy and texture formats.
4. **Cheaper submission:** evaluate two-vertex `GU_SPRITES`, batch solid quads, use GE clear for full-target clears, cache redundant GU state and retain painter order.
5. **Explicit GE protocol:** flush before draw-buffer/scissor changes; invalidate redundant-state cache on list restart; use a hardware-proven render-to-texture barrier; reject source==destination; synchronize readback, command-list reuse, update/destroy and eviction whenever pending GE may reference the resource. Ordinary target switches need no CPU sync only after this protocol passes the probe.
6. **Less Allegrex CPU work:** cache render maps, use tested fixed-point conversion, remove avoidable per-draw floating-point/int64 work, reuse exporter scratch arrays and cache static text/tile metadata only after profiles identify them.
7. **Windowed rendering:** begin with a wallpaper-only cached base keyed by canvas/wallpaper/override/background/gamma. All icons, windows, taskbar, toasts, tutorial, dragged items, Niko/effects and cursor remain dynamic. Expand to icons/window chrome only behind an exact visual-state key and after measurements; include language, hover/focus, move/minimize/order, timer, modal/toast, tutorial fade, theme/wallpaper/gamma and return-from-CG tests.
8. **Texture formats:** keep XNB and CPU-side pixels RGBA8888. Convert only eligible static textures at upload; fonts, masks, streaming updates and CPU-consumed assets remain RGBA8888 unless given a separate proven path. Test 5650/5551 by category, then swizzling only if texture fetch is implicated.
9. **Release gate:** PPSSPP correctness, the full physical-PSP matrix, soak, clean release build, unit/core tests and a recorded CSO SHA-256. `psp-check` is documented as dependency/input validation, not as a runtime test.

## Builder discretion

The builder may choose exact data structures and log formatting, provided reports contain the required metrics and older logs remain comparable. The builder must not change target quality, add frameskip, reduce logic rate or introduce worker-thread V execution. Any hardware-specific barrier or target allocation rule that cannot be validated remains synchronous/conservative until proven safe.
