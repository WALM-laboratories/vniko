# OneShot PSP Performance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Achieve repeatable 60 Hz frame pacing on physical PSP-3000 in every mandatory OneShot fullscreen and windowed scene from the spec, without reducing game logic, hiding stalls with frameskip or regressing protected visuals and behavior.

**Architecture:** Keep the unchanged V core/Linux exporter and the existing native GU/GE shim. Add an opt-in physical-device profiler, capture a baseline, then make small renderer, cache and allocation changes in separate CSO builds; use PPSSPP only for correctness and screenshots.

**Tech Stack:** PSPDEV/psp-gcc, PSP GU/GE, C99, V-generated C, Python 3 unittest, PPSSPP, physical PSP-3000/ARK-5, CSO/maxcso.

**Spec:** [OneShot PSP Performance Design](../specs/2026-12-03-psp-performance-design.md)

## Global Constraints

- Do not edit `vostaker/core`, `vostaker/exporters/linux_sdl2` or `vostaker/v_linux`; adapt only PSP build copies and files under `vostaker/exporters/psp`, plus root Makefile targets.
- `make psp` from `vostaker/` remains the non-profile release and produces `exporters/psp/dist/ISO/OneShot-PSP.cso`.
- Target PSP-3000, ARK-5 and `MEMSIZE=1`; pass at 333 MHz without requiring an overclock. Retain the existing 383 MHz configuration as an optional compatibility run if available.
- Preserve the 640x480 logical game canvas, 576x324 desktop canvas, readable thin fonts, tutorial layout, map sharpness, R cursor click and SND0.
- No frameskip, lower logic rate, blanket resolution reduction or dynamic resolution as a performance fix.
- PPSSPP at 1x validates functionality only; performance acceptance comes from three physical-PSP runs per scene and the numeric vblank-relative gate in the spec. Every mandatory steady-state scene must pass; none may be excluded after measurement.
- `make psp-check` checks dependencies/inputs only and is never cited as a runtime or rendering test.
- The workspace is not a Git repository. After each accepted task, retain its CSO, SHA-256 and hardware report under a task-named results directory instead of adding fictional commit steps.

## Review Focus

- **Stale desktop output:** moving/resizing a window, changing hover/focus/theme/wallpaper, updating the timer or opening a modal must invalidate or bypass the cache; Task 6 includes screenshot sequences for every case.
- **GE target hazards:** rendering a target and sampling it later must not race after synchronization is removed; Task 4 tests normal, masked-transition and readback paths and retains mandatory barriers.
- **Fixed-point rounding:** logical-to-stored coordinates must not drift, crop a final tile row or move the cursor hit position; Task 5 pins host-side boundary cases and 1x screenshots.
- **Resource lifetime:** no texture/target may be updated, freed or reused while a GE list can reference it; Tasks 2 and 4 include command-list exhaustion, pending update/destroy and a 20-transition soak.
- **Wrong test binary:** the existing composition probe does not link the production renderer; Task 1 creates a new probe linked directly against `psp_render.c` and `sdl_psp.c`, which Tasks 3, 4 and 8 extend.
- **Misleading measurements:** average FPS and profiler overhead can hide stutter; Task 1 records p95/p99 and >20/33/50 ms frames and compares profile versus release overhead.
- **Protected text/map quality:** format and batching changes must not erase font atlases or reduce tile resolution; Tasks 3, 8 and 9 include text/tutorial/map screenshot checks.

---

### Task 1: Physical-PSP profiler and reproducible baseline

**Files:**
- Create: `vostaker/exporters/psp/runtime/psp_perf.h`
- Create: `vostaker/exporters/psp/runtime/psp_perf.c`
- Create: `vostaker/exporters/psp/runtime/game_perf_psp.v`
- Create: `vostaker/exporters/psp/runtime/report_perf.py`
- Create: `vostaker/exporters/psp/tests/test_report_perf.py`
- Create: `vostaker/exporters/psp/tools/ppsspp_smoke.sh`
- Modify: `vostaker/exporters/psp/runtime/psp_render.c`
- Modify: `vostaker/exporters/psp/runtime/psp_render.h`
- Modify: `vostaker/exporters/psp/runtime/game_audio_psp.c`
- Modify: `vostaker/exporters/psp/runtime/game_audio_psp.h`
- Modify: `vostaker/exporters/psp/boot/host.c`
- Create: `vostaker/exporters/psp/tests/render_probe.c`
- Create: `vostaker/exporters/psp/tests/fixtures/README.md`
- Modify: `vostaker/exporters/psp/runtime/adapt_texture_sources.py`
- Modify: `vostaker/exporters/psp/Makefile`
- Modify: `vostaker/Makefile`

**Interfaces:**
- Produces C calls used by the PSP copies of the game and desktop loops:
  - `int psp_perf_enabled(void)`
  - `void psp_perf_begin_frame(void)`
  - `void psp_perf_after_update(void)`
  - `void psp_perf_after_draw(void)`
  - `void psp_perf_after_present(int map_id, int windowed)`
  - `void psp_perf_scene(const char *name)`
  - `void psp_perf_flush(void)`
  - `void psp_perf_limiter(uint64_t elapsed_us)`
- Produces `make render-probe`, linking `tests/render_probe.c` with production `runtime/psp_render.c`, `runtime/sdl_psp.c` and their production GC/allocation dependencies. It never substitutes `compositor.c` for the renderer.
- Produces renderer snapshots consumed by `psp_perf.c`:
  - `void psp_render_stats_snapshot(PspRenderStats *out)`
  - `PspRenderStats` contains cumulative draw calls, quads, vertices, vertex bytes, batch flushes, texture binds, target switches, list finishes/syncs, readbacks, upload bytes, texture bytes and EDRAM used/free/high-water bytes.
- Produces audio counters: output errors, output calls, mixes exceeding the 46 ms output-buffer budget, maximum mixer time and semaphore wait time. These do not claim to detect every hardware underrun; audible dropouts are recorded separately.
- `make psp-profile` creates `exporters/psp/build/profile/OneShot-PSP-profile.cso` in a separate build tree and never overwrites the release CSO.
- `python3 exporters/psp/runtime/report_perf.py BASELINE.csv CANDIDATE.csv --output REPORT.md` compares scenes without changing either CSV.

- [x] **Step 1: Write failing report tests**

Test two named scenes across three runs. Assert scene grouping by `(scene, mode, map_id)`, median frame time, p95/p99 using nearest-rank percentiles, counts above 20/33/50 ms, median presented FPS, and deltas for draw calls, vertices, target switches, sync time, EDRAM high-water and audio output/mixer-overrun counters. Assert that an empty scene and mismatched scene names produce explicit errors rather than a misleading zero improvement.

- [x] **Step 2: Run the tests and confirm the failure**

Run: `python3 -m unittest exporters/psp/tests/test_report_perf.py -v` from `vostaker/`.
Expected: FAIL because `runtime/report_perf.py` and its parsing/percentile API do not exist.

- [x] **Step 3: Implement native timing, counters and reports**

Use `sceKernelGetSystemTimeWide()` for monotonic microsecond timing. Extend the existing `GamePerf` method boundaries through `game_perf_psp.v`; do not create a second main loop. Instrument boot, desktop/title, game, restart and WALM. Measure update, draw submission, GU finish/sync, readback, vblank wait, trim/upload/GC, `GameClock.wait()` and actual post-swap `present -> present` interval separately. Count exactly what the code submits; call bandwidth values estimates, never measured EDRAM bandwidth.

Use a preallocated 8,192-entry frame-interval ring (enough for a 60-second capture) plus a bounded 50 µs histogram for long soak runs. Do not log slow frames to unbuffered `boot.log`. Write `ms0:/PSP/SAVEDATA/OSHT00001/perf-NNN-scene.csv` only on capture stop, scene change or clean exit. CSV/overlay work resets the previous-present timestamp and is excluded from samples.

Controls in the profile build: `L+Select` selects a named scene while stopped, `R+Select` starts/stops capture, and `L+R+Select` toggles the overlay. Stop flushes CSV. The shim consumes these chords so they cannot also click, mash text or open a menu; unmodified buttons retain their behavior. Take overlay counter snapshots before drawing it.

For hardware acceptance captures, request `scePowerSetClockFrequency(333, 333, 166)` in the profile build and link `-lpsppower`. Label a run ineligible for acceptance if the CPU/bus readback differs; diagnostic captures remain available. Record actual CPU/bus, requested PLL, kernel total/max free memory and operator-supplied ARK Extra RAM mode (`unknown` is valid). Match the release run's clocks with ARK's settings. Attach the final CSO SHA externally after packaging.

The versioned CSV header contains build identifier, requested/actual frequencies, ARK memory-mode metadata, scene, mode, map ID, present intervals and every counter in `PspRenderStats`, plus kernel total/max free, GC heap/free/collection count/total/max time and audio counters. Sample GC/kernel memory every 60 frames and at allocation failure; use the bundled GC start/collection callbacks for maximum collection time. Preserve compatibility by appending new columns at the end and requiring the header version.

- [x] **Step 4: Add profile/release and smoke-test targets**

Compile profile objects with `-DPSP_PERF=1`; release uses `-DPSP_PERF=0` and compiler-disabled counters where practical. Add `make psp-profile`, and `make psp-deploy PSP_MOUNT=/absolute/mount PROFILE=0|1` with an explicit mount-path check and copy into `ISO/`. Add `tools/ppsspp_smoke.sh` with configurable `PPSSPP`, 1x resolution, isolated config and no claim of hardware performance.

- [ ] **Step 5: Verify the profiler build**

Run from `vostaker/`:

```sh
make psp-profile PSPDEV="$HOME/pspdev" MAXCSO=/tmp/opencode/maxcso/maxcso
make psp-check PSPDEV="$HOME/pspdev" MAXCSO=/tmp/opencode/maxcso/maxcso
python3 -m unittest discover -s exporters/psp/tests -v
make core-check
```

Expected: both CSO targets build, all Python tests pass and `build/profile/OneShot-PSP-profile.cso` is distinct from the release file. Build and run the new production render probe as a smoke test. Run PPSSPP smoke and verify that start/stop creates a CSV under its sandboxed Memory Stick. Remember that `psp-check` itself only validates dependencies.

Status 2026-12-03: both CSOs, 17 Python tests, `core-check`, `psp-check`, the
production render probe and PPSSPP boot/WALM smoke pass. Console logs verify
`R+Select` start/stop and CSV retrieval at 333/166 MHz; the captures are too
short for acceptance. PPSSPP chord injection remains unverified. The updated
600-interval probe is on the physical PSP, pending an XMB run.
See `results/task-01/README.md`.

- [ ] **Step 6: Measure profiler overhead and capture the hardware baseline**

Run profile and release builds through TWM idle and fullscreen map2 for 60 seconds each. If the profile build changes median frame time by more than 2%, reduce timing/log work before using its absolute FPS; counters may still guide relative investigation.

Generate and preserve the dedicated fixtures/routes listed in the spec: post-intro map2, pre-event map63 `EV009`/`mosaic`, map200 after fireflies/green ambient, pre-interaction map91 `EV064`, and map188 intro/CG. Use the normal save serializer and validate a save/load round trip before measurement.

Capture three 60-second hardware runs for every mandatory steady-state case and save untouched CSVs as `results/task-01/baseline-*`. Record the baseline min-max spread for every primary/non-inferiority metric. No performance experiment is approved before its baseline exists.

Use the spec's finite-effect procedure rather than padding a short effect to 60 seconds. Measure the physical vblank period independently of the game in the production probe. Add optional probe runs at two verified CPU/bus settings with the same workloads (submission-heavy sprites, opaque and blended fills, render-target sampling, and RAM texture sampling). Record each clock pair and median timings. Compare hardware game counters to those workloads to flag CPU, texture-fetch or fill pressure. Estimate traffic from clipped pixel counts, bytes per pixel and blend mode, separating RAM texture pages from EDRAM reads/writes. Do not extrapolate exact FPS or derive bandwidth solely from clock speed.

### Task 2: Correct texture aging and render-target memory accounting

**Files:**
- Modify: `vostaker/exporters/psp/runtime/adapt_texture_sources.py`
- Modify: `vostaker/exporters/psp/runtime/psp_render.c`
- Modify: `vostaker/exporters/psp/runtime/psp_render.h`
- Create: `vostaker/exporters/psp/tests/test_texture_lifecycle.py`

**Interfaces:**
- Consumes the frame boundary and memory counters from Task 1.
- Produces a once-per-present `assets.psp_advance_texture_frame()` adaptation; `psp_touch_texture()` records that frame and never increments it.
- Produces renderer queries for reserved versus active target bytes, exact padded texture-page bytes and current/high-water EDRAM use.
- Produces `assets.psp_texture_resident_bytes()` and `assets.psp_reserve_texture(bytes)` for plain + shaded pages, decoded shade sources and scratch storage. Current-frame textures, direct font/catalog atlases and render targets are pinned.
- Keeps the existing 120-frame idle age, but adds a byte cap and preflight reserve; age alone is not a memory bound.

- [ ] **Step 1: Write failing lifecycle tests**

Use a minimal adapted-source fixture to assert that 100 texture touches within one presented frame leave the frame unchanged, two presents advance it twice, a font atlas without `/` is never selected, and an ordinary path becomes eligible only after more than 120 presented frames. Add budget tests: exact padded-page bytes rather than `w*h*4`, preflight before allocation, current-frame/pinned assets never evicted, shade source/scratch bytes included, and an over-budget current working set produces an explicit diagnostic rather than freeing a live texture. Assert that the normal sweep remains after present.

- [ ] **Step 2: Run the tests and confirm failure**

Run: `python3 -m unittest exporters/psp/tests/test_texture_lifecycle.py -v`.
Expected: FAIL against the touch-incremented LRU clock.

- [ ] **Step 3: Implement frame-based aging and safe accounting**

Advance the LRU frame at the same post-present boundary as the sweep. Track last use for resolved and newly inserted paths consistently. Keep normal eviction after GE completion and preserve direct SpriteFont atlases.

Replace the PSP copy's 64 MiB/256-entry shaded-cache policy and age-only plain policy with one actual-byte budget. From Task 1 measurements set it to the largest warm scene working set + largest simultaneous temporary decode/upload + 2 MiB safety reserve, rounded up to whole MiB and reduced if kernel-free measurements require it. Record the chosen value and derivation in the results document. Preflight every new allocation; evict only unpinned assets not used by the current frame. If a new asset is required during an active GE list, retain the conservative full finish/sync before free until Task 4, then apply its lifetime protocol; count an emergency eviction. Steady-state emergency evictions must be zero.

Add current/high-water texture/source/scratch, kernel and EDRAM values to the Task 1 report. Sample `GC_get_gc_no()` and full GC time; use collection callbacks for maximum pause. Current `shaded_bytes` logical RGBA accounting must not be used as stored-byte proof.

Audit every `psp_render_target_create()` caller. The current worst-case table is: two screen buffers 557,056 bytes; game 524,288; desktop 524,288; transition 524,288; glitch another 524,288. Game + desktop + transition already total 2,129,920 bytes, above 2 MiB. Report logical, active, stored and reserved dimensions and add a simultaneous game + desktop + transition + glitch stress test.

First release transition/glitch targets when their effects end and discard the optional desktop cache under target allocation pressure, after pending GE consumers finish. Recompose the desktop in normal painter order on cache miss or allocation failure. Verify that a windowed transition can still render when the optional desktop target cannot be allocated.

Separately, test active-height storage in the production probe: 393,216 bytes for each game/transition/glitch target and 278,528 for desktop, or 2,015,232 bytes in total including screen buffers, before any guard padding. Account for the allocator's block descriptor limit and its ability to track a free tail; record the actual reservation. Prove that the filtering footprint and readback are within initialized backing storage (including edges/scaling), or retain the padded allocation and lifetime fallback.

Partial Step 3 evidence: frame aging and the EDRAM free-span fix passed their
regressions. A four-target allocation/release probe passed on PSP-3000 at
333/166 MHz without shrinking padded surfaces. The PSP allocation-failure
probe now preserves the exact byte count; capture CSVs report the current
and peak page/source/scratch bytes and the concurrent upload peak. Budget
and preflight still need warm gameplay captures; the HostFS boot capture
cannot establish the limit. See `results/task-01/README.md`.

Один [полный проход HostFS](../../../results/live-benchmark-psp/basement-minecart-t8/README.md)
на PSP‑3000 при 333/166 МГц и куче 22 МиБ завершил 11 сцен, включая подвал
и холодный/тёплый вход на `map200`. На последней карте основные затраты —
обновление акторов и столкновения; медиана кадра около 150 мс. Это
аппаратная база для дальнейших сравнений. Бюджет 32 МиБ из CSO, матрица
устойчивости и целевой темп кадров остаются открытыми.

Ориентир для бюджета страниц: [UndertalePSP1000](https://github.com/mofazz/UndertalePSP1000/releases/tag/under-0.1-psp-1000).
В исходном патче рантайма есть загрузка T4/T8 по смещению сразу в
страницу, точный счётчик байтов, LRU с защитой страниц текущего кадра
и ожидание GE, если без этих страниц места нет. Для OneShot применим
этот порядок выделения и вытеснения; размер кэша Undertale (4 МиБ)
не переносить. Измерить отдельно страницы, исходники XNB и временные
буферы на подвале, `map188` и `map200`, а затем проверить резерв и
видимые эффекты. [Sally Face Vita](https://github.com/PupueStudios/Sally-Face-Vita)
показывает подготовку ресурсов на ПК, но опубликованный README не даёт
данных о рабочей памяти PSP.

- [ ] **Step 4: Verify long-run resource behavior**

Run unit tests, `make psp`, `make psp-check` and `make core-check`. On PPSSPP and physical PSP, perform the map2↔map3 20-transition route, map63 mosaic, map91 glitch and map188 Niko CG, then return to TWM. Continue with the 10-minute post-warm-up soak. Expected: visible text remains, no shutdown/black target occurs, no emergency eviction occurs in steady state, EDRAM growth after a same-scene return is zero, and fifth-return live/kernel memory differs from the first warm return by at most 256 KiB with no monotonic growth.

- [ ] **Step 5: Save the accepted checkpoint**

Save hardware comparison, CSO and SHA-256 under `results/task-02/`. Memory high-water is the primary metric; timing non-inferiority uses the spec's baseline-spread/2% margin. Keep active-height allocation only with valid production-probe output.

### Task 3: Reduce batch geometry and solid-rectangle submissions

**Files:**
- Modify: `vostaker/exporters/psp/runtime/psp_render.c`
- Modify: `vostaker/exporters/psp/runtime/psp_render.h`
- Modify: `vostaker/exporters/psp/tests/render_probe.c`
- Modify: `vostaker/exporters/psp/Makefile`

**Interfaces:**
- Consumes Task 1 renderer counters.
- Preserves `psp_render_draw`, `psp_render_fill` and `psp_render_clear` signatures and painter ordering.
- Adds counters for solid quads and GE clears so vertex/draw-call reductions are visible in reports.

- [ ] **Step 1: Add a failing graphics-probe expectation**

Extend the production `psp_render.c`/`sdl_psp.c` probe with adjacent solid rectangles, textured quads sharing a page, normal/add blending and painter order, source clipping, a full-target clear and target-to-screen sampling. Require equivalent output pixels and, for equivalent sprite quads, two vertices per quad rather than six.

- [ ] **Step 2: Run the probe against the old renderer**

Build and run the probe in PPSSPP, then on PSP. Expected: the output reference passes where supported, but the new two-vertices-per-quad and batched-solid counter assertions fail.

- [ ] **Step 3: Implement two-vertex sprites, solid batching and GE clear**

Change the textured/solid batch representation to two `GU_SPRITES` vertices per axis-aligned quad while preserving UV orientation, per-vertex color, filtering, blending and clipping. Route `solid_rect()` through batch kind 3 instead of flushing and issuing a separate draw. Use `sceGuClearColor()`/`sceGuClear(GU_COLOR_BUFFER_BIT)` for a full current-target clear after flushing prior work; do not use it for partial rectangles.

Do not merge across texture page, blend, filter, alpha-threshold or target changes. Keep one defensive path for any GU_SPRITES restriction discovered on hardware.

- [ ] **Step 4: Verify pixels and hardware performance**

Run the probe, normal PPSSPP smoke, tutorial/text screenshots, fullscreen map2, windowed OneShot and a masked map transition. Compare 1x screenshots against Task 1 references. In the same hardware scene, sprite vertex bytes should fall by about 66.7% before unrelated overlay/readback work; require equal output and improved or equal frame pacing.

- [ ] **Step 5: Save or discard the experiment**

Save the report/CSO/SHA under `results/task-03/` only if hardware accepts it. Vertex bytes are the primary structural metric; present-interval/frame-work changes must beat the baseline spread to be called a speed win, and other timings obey the non-inferiority margin. If GU_SPRITES is not faster despite fewer vertices, retain it only for the demonstrated vertex/memory benefit with correct output; otherwise restore the baseline renderer.

### Task 4: Remove synchronous GE waits from ordinary target switches

**Files:**
- Modify: `vostaker/exporters/psp/runtime/psp_render.c`
- Modify: `vostaker/exporters/psp/runtime/sdl_psp.c`
- Modify: `vostaker/exporters/psp/runtime/psp_render.h`
- Modify: `vostaker/exporters/psp/tests/render_probe.c`

**Interfaces:**
- Preserves SDL target semantics and Task 1 `PspRenderStats` field names.
- Adds separate counters for target switches, mandatory full syncs, readback syncs and present syncs.
- Produces an explicit `finish_list()` policy: present, command-list exhaustion, readback, shutdown and unsafe resource destruction may synchronize; an ordinary target switch alone may not.

- [ ] **Step 1: Add target-hazard probe cases**

The production probe must render A, sample A into B, sample B to screen, switch back without an intervening readback, and repeat with different scissor sizes. Add `capture_map_transition`, glitch A→B→A, source==destination rejection, readback, enough alternating work to exhaust/restart the command list, texture update with pending GE, destroy with pending GE and destroy-after-present. Compare all output against known pixels.

- [ ] **Step 2: Confirm the old synchronous counter behavior**

Run the probe with the Task 1 counters. Expected: ordinary target changes produce extra finish/sync counts; this is the measured baseline, not an assumption that every wait is expensive.

- [ ] **Step 3: Keep target changes inside the current display list**

Apply this exact protocol:

1. Flush the current batch before every draw-buffer/scissor change.
2. Issue target changes in the open list; invalidate all cached redundant GU state whenever a list starts/restarts.
3. Before sampling a just-rendered target, flush its batch and apply `sceGuTexFlush()` plus any additional barrier proven necessary by the production probe. Reject source==destination explicitly.
4. `psp_render_present()` performs normal end-of-frame completion; `psp_render_read()` remains fully synchronous.
5. Before texture update, destroy, eviction or command-list memory reuse, ensure no unsubmitted/executing list can reference the resource. Until per-resource fencing exists, this means a conservative finish/sync. Record these mandatory syncs separately.
6. If the probe cannot prove same-list target ordering on real hardware, retain synchronous target changes and report the failed experiment; do not ship intermittent corruption.

Do not introduce double-buffered CPU frame submission in this task. That is a separate later experiment only if one sync per frame remains a proven bottleneck.

Partial Step 3 evidence: the production probe's A→B→screen→A sequence went
from three switch syncs to zero on PSP-3000. Target pixels, texture
update/destruction and forced list restart passed on PSP and PPSSPP.
Game-route and frame-pacing acceptance remain open. See
`results/task-01/README.md`.

- [ ] **Step 4: Verify correctness and the sync budget**

Run the production probe on PPSSPP and PSP, then map63 mosaic capture/readback, map91 glitch A→B→A, windowed OneShot and the map2↔map3 20-transition route. Expected steady-state scenes have no target-switch syncs and normally one present sync per frame; readbacks may add documented syncs. Any tearing, stale target, flicker or intermittent black frame rejects the change.

- [ ] **Step 5: Compare physical-PSP frame pacing**

GU-sync time is the primary metric and must improve beyond the baseline min-max spread; other timings use the non-inferiority margin. Save `results/task-04/` with separate fullscreen and windowed reports.

### Task 5: Cache coordinate mapping and redundant GU state

**Files:**
- Create: `vostaker/exporters/psp/runtime/render_math.h`
- Create: `vostaker/exporters/psp/runtime/render_math.c`
- Create: `vostaker/exporters/psp/tests/test_render_math.c`
- Modify: `vostaker/exporters/psp/runtime/sdl_psp.c`
- Modify: `vostaker/exporters/psp/runtime/psp_render.c`
- Modify: `vostaker/exporters/psp/Makefile`

**Interfaces:**
- Produces host-testable `PspRenderMap`, `psp_render_map_init(...)` and `psp_render_map_rect(...)`. Retain the reference transform's floating-point scale/offset for the initial cached path.
- `SDL_RenderSetLogicalSize()` and `SDL_SetRenderTarget()` invalidate/recompute the cached map; draw calls never rebuild it.
- Produces a GU state cache invalidated on every new display list. It covers texture format/function/filter/wrap, blend and alpha state; texture page identity and target generation still force the required bind/flush.

- [ ] **Step 1: Write failing host-side math tests**

Pin 640x480→512x384, 576x324→480x272, 480x272→480x272, letterboxed offsets, negative coordinates, odd source/destination sizes and the last visible pixel. Compare against the existing floating-point reference with the existing round-half-up rule; allowed difference is zero for all pinned rectangles. Include cursor/window logical coordinate round trips.

- [ ] **Step 2: Run host tests and confirm failure**

Run the new `make test-render-math` target. Expected: FAIL to link/run because the pure mapping module does not exist.

- [ ] **Step 3: Implement cached mapping and GU state updates**

First cache the existing transform on logical/target changes and keep its rounding. Test fixed-point as a separate experiment only if rectangle mapping remains expensive. Keep the fractional SDL entry point and the old path for any coordinates where the parity tests or tile-edge captures expose drift.

In `psp_render.c`, submit only changed GU state and invalidate cached state after `sceGuStart()`. Never cache away a mandatory cache writeback, `sceGuTexImage()` page bind or render-target hazard barrier.

Host mapping parity now passes on six transforms. The hardware probe covers
cached state across list restarts and target switches. The alternating-page
submission test took 1,542 → 1,098 µs; game timing and visual acceptance
remain open. See `results/task-01/README.md`.

- [ ] **Step 4: Run parity and performance checks**

Run host math tests, all Python tests, `make psp`, `make psp-check`, `make core-check`, the GE probe and 1x PPSSPP screenshot comparisons. On PSP compare draw CPU time and texture/state bind counters in TWM, fullscreen and windowed map2. Reject any 1 px layout drift or changed cursor hit mapping.

- [ ] **Step 5: Save the checkpoint**

Save `results/task-05/` with host output, hardware reports, CSO and SHA-256. Draw-submission CPU is primary; compare against baseline spread and preserve other metrics within their non-inferiority margins.

### Task 6: Make windowed desktop caching correct and event-driven

**Files:**
- Modify: `vostaker/exporters/psp/runtime/wme_view_psp.v`
- Modify: `vostaker/exporters/psp/runtime/adapt_texture_sources.py`
- Create: `vostaker/exporters/psp/runtime/desktop_cache_psp.v`
- Create: `vostaker/exporters/psp/tests/desktop_cache_test.v`
- Modify: `vostaker/exporters/psp/Makefile`

**Interfaces:**
- Produces `DesktopBaseKey` and `fn psp_desktop_base_key(session GameSession) DesktopBaseKey` containing canvas, resolved wallpaper/override, wallpaper layout/background and gamma. The first safe cache contains wallpaper only.
- Produces `desktop_cache_rebuilds` in the profiler and preserves `draw_desktop_cached(mut host, session, game_frame)!` as the windowed composition entry point.
- Every non-wallpaper layer initially remains dynamic: icons, all window chrome/content, OneShot game frame, taskbar, toasts, tutorial/modals, dragged items, desktop Niko/flash and cursor. No stale pixels are covered by drawing a second copy on top.
- An optional expansion introduces `DesktopVisualKey` only after the wallpaper-only pass is correct and measured.

- [ ] **Step 1: Write failing cache-key and V host tests**

For the base key, fixtures must change it for canvas, wallpaper, override, wallpaper geometry/background and gamma, but not for game-only movement, cursor, taskbar text or language. For the optional expanded key, tests additionally cover OneShot/other-window geometry, display order, focus/hover, minimize animation, desktop/filesystem revision, icon positions, theme, language and tutorial visual state.

Run the new `make test-psp-v` target from `vostaker/`. It stages unchanged Linux exporter sources plus host-compatible PSP helpers/tests with host SDL/OpenAL. Expected: FAIL because the current cache is keyed only by OneShot window ID and the helpers are absent.

- [ ] **Step 2: Replace the current whole-desktop snapshot with a wallpaper-only base**

Refactor the PSP-adapted desktop draw into ordered base and dynamic passes. Cache only the wallpaper/background and rebuild on a changed base key. Draw all other layers in original order every frame, including full-screen modal dimming. Keep the game frame out of the wallpaper target and preserve the existing maximized composition path, which also samples `game_frame`.

Do not skip `tick_desktop()` or world integration merely because OneShot is maximized. Do not carry over the existing whole-desktop cache simply because it already builds.

Experiment ruling: the physical PSP probe took 600 µs to draw the wallpaper
directly and 2,618 µs to copy it from a 480×272 EDRAM target. The target cache
is rejected. The candidate reuses only the wallpaper layout, draws the original
texture directly and retains the original painter order for all live layers.
Windowed game pacing and the visual route below remain unverified.

- [ ] **Step 3: Verify every stale-output scenario before expanding the cache**

At 1x in PPSSPP and on PSP, capture windowed-OneShot sequences for cursor hover, window drag/resize, minimize/restore, focus/order, taskbar clock/timer, wallpaper/theme/gamma/language change, tutorial highlight/fade, delete/settings modals, toasts, dragged icon, Niko desktop art, return from map188 CG and maximize/restore. Expected: no ghosting or one-frame-old state. A TWM-idle-only test is insufficient.

- [ ] **Step 4: Expand only the measured expensive static layers**

If the profile still shows windowed desktop draw as dominant, add icons and stationary window chrome to the cached pass behind `DesktopVisualKey` and `desktop_changed`. Keep OneShot content, taskbar/toasts/tutorial/modals/drag/Niko/effects/cursor dynamic. Re-run Step 3. If the remaining cost is not significant, stop at wallpaper-only.

- [ ] **Step 5: Verify the actual windowed win**

In a stationary windowed scene, cache rebuilds must be zero until a cached visual input changes. Windowed update+draw time is primary and must improve beyond baseline spread for an expansion; the wallpaper-only correctness fix may be retained without a speed win. Compare against Tasks 1 and 4, preserve other metrics within their margins, and save `results/task-06/`.

### Task 7: Remove measured per-frame map allocations without changing core

**Files:**
- Create: `vostaker/exporters/psp/runtime/game_map_draw_psp.v`
- Create: `vostaker/exporters/psp/tests/tile_draw_parity_test.v`
- Modify: `vostaker/exporters/psp/runtime/adapt_texture_sources.py`
- Modify: `vostaker/exporters/psp/Makefile`

**Interfaces:**
- Produces `fn psp_visible_tiles_into(layer gamescript.TileLayer, sets []gamescript.TileSet, cam gamescript.Vec2, tile_size gamescript.Vec2, wrapping bool, alpha f32, mut out []gamescript.SpriteDraw) !` in the PSP `main` module.
- Adds retained `GameAssets` scratch slices for visible sprites and depth actors. Clearing a slice resets length but retains capacity; no cached runtime entity state is shared between maps.
- Uses the existing public core tile methods and duplicates only the small visible-window iteration required to fill the supplied buffer; `vostaker/core` remains unchanged.

- [ ] **Step 1: Write failing parity tests**

For each fixture, compare length and every `SpriteDraw` field against `core.gamescript.TileLayer.visible_tiles()`. Cover idle/moving camera, negative and positive wrapped cameras, map edges, odd dimensions, empty tiles and multiple tilesets. Reuse one output buffer across calls and assert that no old entries leak into the result.

- [ ] **Step 2: Run the V parity test and confirm failure**

Run the `make test-psp-v` target created in Task 6. Expected: FAIL because `psp_visible_tiles_into` is absent.

- [ ] **Step 3: Implement retained scratch buffers in PSP build copies**

Adapt base-layer drawing to clear and refill the retained visible-sprite buffer, then draw immediately before the next layer reuses it. Reuse the depth-actor array capacity while preserving its stable order tie-break and every actor. Leave priority-row behavior and map transition logic unchanged.

Do not add another prepared-layer cache, map-data cache or offscreen cull; those already exist. Do not proceed to a static text cache in this task.

The PSP-only tile and depth-actor scratch buffers are implemented. The host
tile test matches the core `SpriteDraw` sequence and checks retained capacity
while varying camera and wrapping. The work was independent of Task 6's
wallpaper cache; game timing and long-run memory acceptance remain open.

- [ ] **Step 4: Verify parity and memory stability**

Run `make test-psp-v`, all Python tests, release/profile builds, `psp-check` and `core-check`. On PSP compare walking and idle maps, wrapping maps, dense actors and 20 transitions. Expected: identical output/order, lower update/draw CPU or fewer GC-related slow frames, and scratch capacity reaches a stable high-water rather than growing each frame.

- [ ] **Step 5: Gate on measurements**

If `update_ms` and GC were not significant in Task 1 and this change gives no hardware benefit, do not keep the duplicated tile iteration merely for elegance. Save an accepted result under `results/task-07/` or record the rejected experiment with its evidence.

### Task 8: Reduce suitable texture storage without touching font/map resolution

**Files:**
- Modify: `vostaker/exporters/psp/runtime/adapt_texture_sources.py`
- Modify: `vostaker/exporters/psp/runtime/psp_render.c`
- Modify: `vostaker/exporters/psp/runtime/psp_render.h`
- Modify: `vostaker/exporters/psp/runtime/sdl_psp.c`
- Modify: `vostaker/exporters/psp/tests/render_probe.c`

**Interfaces:**
- Keep XNB/PSPX and CPU pixels unchanged. The PSP asset loader selects eligibility by explicit static-asset allowlist and passes it to the native upload path; all other upload callers default to RGBA8888.
- `PspRenderTexture` stores its format and exact byte count; `apply_batch_state()` selects the matching `GU_PSM_*` mode.
- Fonts/SpriteFonts, transition masks and the current tileset/autotile logical/stored resolutions remain unchanged.

- [ ] **Step 1: Write failing build and conversion tests**

Test allowlisted opaque pages as 5650, cutout pages with both alpha 0 and 255 as 5551, and rejection of any intermediate alpha. Fonts, masks, streaming, CPU-consumed assets and shaded variants remain RGBA8888. Verify actual padded bytes, transparent edges, filtering, and unchanged logical dimensions.

- [ ] **Step 2: Run tests and confirm failure**

Run `make -C exporters/psp render-probe` from `vostaker/` and execute the probe in PPSSPP. Expected: the existing RGBA path renders, but eligible test pages do not meet the new format and byte-count expectations.

- [ ] **Step 3: Implement conversion at upload/staging time**

Convert once into the selected page format during static upload, after determining the final pixel dimensions and checking that the resulting texels meet the alpha policy. Perform the required D-cache writeback. Track the exact page allocation and account for conversion time in load latency. Evaluate swizzling separately only if hardware data implicates texture fetch.

- [ ] **Step 4: Verify appearance and memory on hardware**

Compare text, tutorial, maps with transparency, CG, lightmaps and windowed/fullscreen targets at 1x. Require unchanged geometry and no transparent-edge halos. Confirm lower main-RAM texture high-water and improved/equal frame pacing; color precision differences beyond the selected format are a failure.

- [ ] **Step 5: Save or narrow the format policy**

Save `results/task-08/` with per-category memory and performance results. The primary metric is resident page bytes; keep a category only if the byte saving is measured, visual checks pass and timing stays within the spec's non-inferiority margin.

The renderer probe validated 5650, 5551 and intermediate-alpha fallback on
physical PSP. The wallpaper experiment halved padded pages but worsened upload
time and changed filtered pixels on three of four wallpapers. No category is
enabled in the game. See `results/task-08/README.md`.

### Task 9: Final performance and release gate

**Files:**
- Create: `vostaker/exporters/psp/docs/performance-results.md`
- Modify only if needed for verified fixes: files owned by the earlier tasks
- Produce: `vostaker/exporters/psp/dist/ISO/OneShot-PSP.cso`

**Interfaces:**
- Consumes all accepted task reports and the original baseline.
- Produces one release CSO, one SHA-256, a scene-by-scene hardware table and a list of rejected/neutral experiments.

- [ ] **Step 1: Run the complete automated checks**

From `vostaker/`:

```sh
python3 -m unittest discover -s exporters/psp/tests -v
make test-render-math
make test-psp-v
make core-check
make -C exporters/psp render-probe PSPDEV="$HOME/pspdev"
make psp-check PSPDEV="$HOME/pspdev" MAXCSO=/tmp/opencode/maxcso/maxcso
make psp PSPDEV="$HOME/pspdev" MAXCSO=/tmp/opencode/maxcso/maxcso
sha256sum exporters/psp/dist/ISO/OneShot-PSP.cso
```

Expected: all applicable tests pass, the probe and clean release CSO are produced, and profile-only overlay/logging code is not active in the release build. If an optional experiment was rejected, omit only its unshipped tests and record the reason.

- [ ] **Step 2: Run PPSSPP correctness at realistic 1x settings**

Use PSP-3000 model, 333 MHz, 1x, no frameskip, sound enabled and no texture replacement/upscaling. Verify boot, TWM text, tutorial, windowed/fullscreen OneShot, R click, transitions, Niko art and a 55–60 second idle. PPSSPP crashes/black screens are blockers; PPSSPP FPS is not recorded as the release result.

- [ ] **Step 3: Run the physical-PSP acceptance matrix**

At 333 MHz CPU and 166 MHz bus, run the full [acceptance matrix](../specs/2026-12-03-psp-performance-design.md#mandatory-scenes-and-fixtures), including three 60-second runs per steady-state case, three repetitions per finite effect, 20 map transfers and the 10-minute soak. Apply the spec's vblank-relative gate to every mandatory case. Report p95/p99 and all >20/33/50 ms counts. Verify pacing on the release build with the same settings using frame-counting capture or an external video check; use the profile build for internal phase attribution.

If a scene misses the target, select the next experiment from the trace:

| What the trace shows | Next experiment |
|---|---|
| Work finishes early, but waits miss a vblank | Compare the existing limiter plus vblank wait against vblank-based pacing in sync with logical deadlines. Verify movement, tween timing and input edges; do not lower logic rate. |
| Windowed composition dominates after cache correction | A/B a clipped direct-to-window pass for frames without effects or snapshots, keeping the target path for reads/transitions/glitch. Verify scaling, occlusion and sampling on PSP. |
| Mosaic readback or per-tick overlay upload dominates | Keep one snapshot and test processing at its actual active size with the same mask coordinates and authored tick count. Compare all effect frames before keeping the change. |
| Allocation, file reads, decode, or mixer lock aligns with spikes | Fix the measured source alone: reuse allocation buffers, prefetch known assets within the byte budget at a real scene boundary, or move audio refill out of the mixer lock. Verify cold/warm loads and audible continuity. |

Use the same fixtures and timing margins to accept a follow-up. Unresolved mandatory failures stay visible in the report.

Follow-up for the title: the steady title reuses its existing game target
when the visible content key is unchanged. Three physical-PSP HostFS A/B
pairs improved windowed title throughput from 18.80–19.18 to 28.99–29.20 FPS
with matching target pixels and unchanged EDRAM reservation. Map rendering
and final CSO pacing remain open; see `results/task-01/README.md`.

Map2 attribution: four read-only PSP draw functions now take `GameSession`
by reference, removing repeated 9,544-byte copies. In the HostFS comparison
the windowed draw median fell from 50.33 to 43.44 ms, and the fullscreen
median from 39.56 to 33.55 ms. Priority rows and window composition are
the largest timed draw phases remaining. See `results/task-01/README.md`.

Sparse priority rows now skip empty cells before resolving the sprite.
The map2 priority phase dropped from roughly 9.9 to 5.0 ms in both modes.
Present waited longer for GE; fullscreen throughput was unchanged in
this one pass. The next experiment is clipped direct window composition.

Fullscreen map2 GE follow-ups: skipping normal blending for opaque and
binary-alpha tiles matched pixels but did not change frame pacing beyond
noise; using `GU_SPRITES` for nearest target copies also lacked a timing win
and changed sampled pixels. Both were rejected. See `results/task-01/README.md`.

- [ ] **Step 4: Check protected functionality and resource stability**

Verify readable thin TWM/OneShot text, original-fitting tutorial, sharp map tiles without page-boundary artifacts, R cursor click, saved profiles, window geometry/modals/taskbar, fullscreen scaling, XMB ATRAC3+ audio, and no shutdown across CG/map transitions. EDRAM and texture high-water must plateau when revisiting the same scenes.

- [ ] **Step 5: Publish the result**

Record the final CSO path, byte size and SHA-256 in `docs/performance-results.md`, together with baseline versus release hardware metrics and rejected experiments. Copy the release CSO to removable media only through an explicit `PSP_MOUNT` deployment command.

## Диагностика медленного кадра: трасса Perfetto

Обычный CSV остаётся основой для замеров. Его покадровые суммы не показывают
порядок вложенных действий. Для поиска причины конкретного длинного кадра
собираем отдельную короткую трассу с аппаратной PSP; визуализация работает на ПК.

- [x] `runtime/psp_trace.{c,h}`, `tests/test_psp_trace.py`: до 8192 интервалов
  в памяти, общий монотонный таймер в микросекундах, запись JSON после
  остановки. Тест проверяет вложенность по времени, отдельную дорожку кадров
  и явный счётчик переполнения.
- [x] `runtime/psp_perf.c`, `runtime/psp_render.c`, `runtime/gc_psp.c`,
  `runtime/adapt_texture_sources.py`: отдельный запуск трассы; отметить кадр,
  обновление, отрисовку, слои карты, композицию TWM, промахи кэша текстур,
  сборку мусора под давлением, ожидания GE и vblank. Из release исключить хуки.
- [x] Через PSPLINK снять map2 в окне и на полном экране, проверить порядок
  событий и сравнить CSV с обычным захватом при тех же частотах и сценарии.
  Время ожидания GE не считать прямым таймингом отдельных GPU-команд.

Итог короткого захвата: [Perfetto и парные CSV](../../../results/hardware/20261204-perfetto.HtW9Y9/).
Отдельные полосы [компоновки TWM](../../../results/hardware/20261204-perfetto-twm.XiNlLT/)
показали, что скачки примерно на 15 мс перемещаются между отрисовкой
тайлов, рамки, значков и курсора. В [контроле с паузой BGM](../../../results/hardware/20261204-perfetto-audio.347eP0/)
медиана отрисовки снизилась с 38,6 до 25,0 мс, но медиана кадра
осталась 50,05 мс. Базовые 60-секундные прогоны CSO и приёмку по
Task 9 этот эксперимент не закрывает.
На пробном [прогоне Tremor](../../../results/hardware/20261204-tremor.85udmI/)
с включённой музыкой оконный p95 кадра снизился с 66,78 до 52,73 мс.
Перед включением декодера в CSO нужны повторные прогоны и проверка звука.

### Фоновая музыка через Media Engine

- [x] Сравнить PCM штатного MP3-декодера PSP с эталоном и проверить
  длину, повтор и одновременное открытие двух дорожек.
- [x] Подготовить PSP-дорожки при упаковке, подключить `sceMp3` для
  фоновой музыки и сохранить прежний путь для исходных ресурсов.
- [x] Проверить воспроизведение в игре через PSPLINK; записать время кадра,
  аппаратно декодированные PCM-кадры и ошибки.
- [ ] Проверить штатный CSO на физической PSP длинным прогоном.

[Результаты Media Engine](../../../results/hardware/20261204-media-engine.xgxtDd/):
медиана полноэкранного кадра 50,05 → 33,37 мс в коротком HostFS-прогоне;
в окне при снижении времени отрисовки медиана кадра осталась 50,05 мс.

### Вывод на GE и работа оконного интерфейса

- [x] Сравнить прямой и штатный fullscreen в режиме `sharp`, сохраняя
  боковые панели и снимок чистой игровой области. [A/B через PSPLINK](../../../results/hardware/20261204-fullscreen-ab.crJFIH/)
  дал 22,65–23,76 → 28,86 FPS и 9,87 → 2,42 мс ожидания GE.
- [x] Проверить обычный переход из прямого полноэкранного прохода:
  [снимок map2 → map3](../../../results/hardware/20261204-twm-font-ab.1DoZQw/).
- [x] Пройти масочный переход и глитч по игровому маршруту HostFS.
- [ ] Проверить резервные пути при наложении курсора и перекрытии окон,
  а также эффекты из штатного CSO на физической PSP.
- [x] Сократить повторную подготовку значков, рамки и панели задач.
  [Повторное использование настроек шрифта](../../../results/hardware/20261204-twm-font-ab.1DoZQw/)
  не дало измеримого выигрыша по времени кадра и не включено.
- [x] Сравнить матрицу GE и VFPU для координат тайлов, stencil-маску на GE,
  SRAM для временных буферов и VFPU для обработки PCM.
- [ ] Отдельно измерить эффект CLUT в игровых сценах со сменой оттенка
  и остаточную аудионагрузку в реальном микшере. Видео и подготовка
  ресурсов идут после замеров загрузки и рывков.

[Проверка четырёх направлений](../../../results/hardware/20261204-ge-offload.FMIFYK/):
кэш команд TWM снизил медиану отрисовки на 9 мс в коротком оконном A/B,
но интервал показа остался 50 мс. Матричный проход меняет пиксели, а
эксперимент с кэшем округлённых границ не ускорил карту. Копии RGB565
одного размера переведены на `sceGuCopyImage`; индексированные варианты
оттенков используют аппаратную CLUT. Дальше — длительный прогон окна
с перемещениями, сменой темы и перекрытиями, игровой замер смены тона
и приёмочные замеры штатного CSO.

[Эффекты, VFPU, SRAM и память](../../../results/hardware/20261204-effects-vfpu-sram/):
VFPU проверен в игровом A/B/A map2, медиана полного кадра не изменилась.
Scratchpad доступен из пользовательского режима; замеры вершинных и
звуковых буферов выполнены в пробнике. Глитч использует копию GE.
Stencil-вариант маски отклонён по времени; сравнение нового
CPU-пути обновления альфы с полным RGBA прошло на PSP.
Замеры map200 и CG локализовали пики выделений по фазам,
но бюджет RAM и длительная аппаратная приёмка остаются открытыми.

## Состояние на паузе — 2026-12-04

Подробная история кандидатов и аппаратные доказательства собраны в
[журнале работ](../../../results/task-01/README.md). Ниже — что принято,
что осталось экспериментом и откуда продолжать. Игровые аппаратные
результаты получены на PSP‑3000 через PSPLINK/HostFS при 333/166 МГц.

| Область | Сделано и проверено |
|---|---|
| Профилирование | Раздельные release/profile, покадровый CSV, Perfetto до 8192 интервалов, выгрузка PSPLINK. В профиле видны обновление, отрисовка карты и TWM, загрузки, GE/vblank, GC и аудио; добавлены пики выделений GC по фазам и выборочная занятость кучи. |
| Сейвы, ресурсы и интерфейс | Замена сейва на FAT с восстановлением `.psp-old`, метаданные `PARAM.SFO`/`ICON0.PNG`, выход через `SDL_QUIT`; освобождение временных целей, учёт RAM/EDRAM, очистка текстур после `present`, закрепление шрифтов. Восстановлены стартовый атлас и кадры пробуждения. Меню и инструкция увеличены; русская инструкция проверена на PSP в окне и fullscreen. |
| Рендерер и карта | GU-батчинг, кэш состояния и преобразований, переиспользуемые массивы тайлов/акторов, разреженный проход приоритетов. Обычная смена целей больше не требует отдельного ожидания CPU: в пробнике A→B→экран→A **3→0** ожиданий. С map2 камера кадрирует **240×180** вместо 320×240, с согласованным преобразованием кликов. |
| Окно и fullscreen | Статичный титул переиспользует готовую игровую поверхность (**~19→29 FPS** в HostFS). Прямой оконный путь включается для чистой полностью видимой области (**14,70→19,28 FPS** в отдельном A/B). Прямой `sharp` fullscreen на map2: **22,65–23,76→28,86 FPS**; снимок перехода map2→map3 проверен. Кэш команд значков, рамки и панели снизил оконную отрисовку **~27→18 мс**, полный кадр остался **~50 мс**. Эти A/B относятся к разным этапам и не складываются. |
| Фоновая музыка | В штатной сборке 65 дорожек `.pspm` для `sceMp3` с учётом задержки и паддинга; при недоступности аппаратного потока используется Ogg. Два цикла совпали побайтно, тестовый PCM отличается от эталона не более чем на 3 единицы. В HostFS fullscreen медиана кадра **50,05→33,37 мс**. |
| Палитры, копии и глитч | Для подходящих одностраничных текстур тон пересчитывается по палитре до 256 цветов; CLUT совпала с RGBA в пробнике с обоими фильтрами и альфа-смешиванием. `sceGuCopyImage` используется для равных RGB565-снимков и глитча: **3,97→0,94 мс** на 512×384, пиксели совпали. В игровом захвате глитча чтений кадра **0**; в начале захвата медиана кадра **116,78 мс**, из них **72,25 мс** — обновление игры. |
| Мозаика | Воспроизведён сбой выделения памяти после тяжёлых сцен. Убраны полноразмерный временный RGBA и чтение всего XNB: красный канал читается блоками 8 КиБ, оверлей 512×384 разбит на шесть полос по 128 КиБ. Один снимок читается с GE, далее меняется только альфа. Пробник: **9,14 мс** на обновление с совпадением пикселей. Маршрут map200 → CG map188 → map200 → map63→179 → map91 завершился без вылета и без резервного fade. Лог фиксирует тики **39…0**: условие логирования пропускает первый тик. Медиана первых 40 интервалов захвата **100,10 мс**, ожидание GE **68,68 мс**. |
| GC и память | В PSP-проходе больше не клонируется список событий каждый тик. На холодном map200 зарегистрировано до **9,14 МиБ** выделений в обновлении и **3,98 МиБ** в отрисовке за один кадр. Прежний пик GC ~86 мс воспроизведён; на возврате в map200 в финальном коротком прогоне худший кадр содержит **278 мс GC**. Окончательный бюджет RAM не установлен. |

**Остались в пробниках или отклонены:** матрица GE изменила пиксели;
кэш осей не ускорил кадр; VFPU сохранил границы (**243→151 мкс**
на 512 прямоугольников, примерно **−0,15 мс** на весь проход карты),
но медиана кадра не изменилась. Доступ к 16 КиБ SRAM из пользовательского
режима подтверждён: заполнение и копия 8 КиБ **75→65 мкс**, 2 КиБ
**17→15 мкс**. Синтетический стереомикс VFPU **238→194 мкс**,
упаковка PCM **156→173 мкс**; три голоса с накопителем в SRAM
**912→803 мкс** с побайтным совпадением PCM. Штатный микшер оставлен
скалярным. Stencil-маска GE совпала по пикселям в EDRAM, но была
медленнее контроля. Tremor не принят из-за испорченного звука.
Кэш пикселей обоев в EDRAM, RGB565 для обоев, оптимизация состояния
шрифта, отключение смешивания тайлов, `GU_SPRITES` для финальной копии
и swizzle не приняты по предыдущим A/B.

Последняя проверенная сборка: 26 Python-тестов, 5 файлов V-тестов
(включая потоковое чтение `mosaic.xnb`), `test-render-math`,
`core-check`, `psp-check`, `make psp`/`psp-profile`, функциональный
smoke PPSSPP и аппаратный пробник рендерера.

| Сборка | Размер, байт | SHA‑256 |
|---|---:|---|
| `OneShot-PSP.cso` на дату замера | 340 459 061 | `58a120cc2e3f872474458d8adaa7938dc788414a016c76feacd36fd4fad53558` |
| `OneShot-PSP-profile.cso` на дату замера | 340 481 105 | `29007138ca99ec0f9b9a7424ce8b50fa6b318d42d423496e5c10255f53664052` |

**Осталось при возобновлении:**

- [ ] Разделить ожидание GE на map179 между картой, смешиванием маски и
  оконной композицией; на map91 локализовать затраты обновления игры.
  Проверить три полных повтора каждого эффекта.
- [ ] Проверить устойчивость оконного кэша при перемещении и перекрытии
  окон, курсоре, смене темы и языка. Замерить CLUT на игровой смене тона.
- [ ] Уточнить источники пиков GC, прогретый рабочий набор и временные
  пики на map200 и CG; измерить повторные визиты и длительный прогон.
- [ ] Запустить штатный CSO на PSP‑3000: первые 60-секундные прогоны окна
  и fullscreen с целью стабильных 30 FPS, затем матрица Task 9, включая
  непрерывность музыки, R‑клик, кириллицу, сейвы и их отображение в XMB,
  выход кнопкой PS и ATRAC3+ «The Prophecy» в XMB. **FPS штатного CSO
  не измерен.** Долгосрочная цель — плавные 60 Гц по критериям дизайна.

## Следующий этап: замечания после игры из штатного CSO

На физической PSP пользователь заметил заметное улучшение и сообщил о
достижении рубежа около 30 FPS. Это игровой отзыв; сопоставимого
инструментального прогона штатного CSO пока нет. Следующий ориентир —
около **50 FPS** (в среднем **20 мс на показанный кадр**) с ровным
интервалом показа, прежней частотой логики и сохранением качества.

| Приоритет | Наблюдение | Проверка и критерий |
|---|---|---|
| 1. Вылет в XMB при установке лампочки | В данных есть две сцены с парой `cg_lightbulb1` / `cg_lightbulb2`: map60 и map226, событие 12. При появлении второго арта первый ещё активен; дальше идёт белая вспышка, а на map60 — титры. Точное место сбоя и причина неизвестны. | Снять `boot.log` пользовательского запуска до следующего запуска игры (он перезаписывается), воспроизвести на эквивалентном сейве и проверить обе ветки. Записать последнее событие, загрузку XNB, выделения/свободную память и состояние отрисовки. Пройти сцену до конца без вылета, с обоими артами и переходом в следующую сцену. |
| 2. Рывки при показе артов и загрузках | В текущем PSP-порту команда `231` синхронно загружает изображение. Загрузка карты читает TMX, готовит геометрию, наборы тайлов и события. Данных о том, сколько времени в сцене лампочки занимает каждый этап, пока нет. | Сначала измерить чтение, декодирование, загрузку текстур в GE и интервалы показа после прогрева. Затем испытать небольшие блоки ресурсов по карте/сцене: логические имена и пути XNB/TMX/TSX и поведение скриптов сохраняются; PSP-загрузчик обращается к подготовленным блокам и сохраняет обычный путь для ресурсов, которых в них нет. Начать с одной сцены CG, ограничить объём предзагрузки и сравнить холодный/повторный запуск, пики RAM и задержку появления первого кадра. |
| 3. Чёткость диалогов | Диалоги OneShot используют ближайшую выборку шрифта, отдельные меню уже используют линейную. На дробном масштабе окна или fullscreen форма штрихов может меняться. | Сравнить на PSP целевую подстройку размера/позиции глифов и фильтрацию только диалогов. Проверить русский и английский текст, переносы, портреты и варианты ответа в окне и fullscreen. Принять вариант по читаемости и времени кадра. |
| 4. Около 50 FPS | Короткие HostFS-замеры и отзыв по CSO дают разные виды доказательств. При частоте дисплея около 60 Гц число FPS само по себе не описывает плавность. | После исправления вылета зафиксировать 60-секундные контрольные прогоны CSO на map2 в окне и fullscreen: покадровые интервалы, пропущенные vblank, p95/p99 и долю кадров длиннее 33/50 мс. По профилю раздельно улучшать CPU, GE и ожидания; не ограничивать логику или показ искусственным режимом 50 Гц. |

### Результаты первой проверки замечаний

[Логи, кандидаты и условия замеров](../../../results/hardware/20261204-retail-feedback/README.md).

- [x] Снять штатный `boot.log` и воспроизвести вылет. Лог со штатного CSO
  обрывается на **map4**; контрольный HostFS воспроизвёл отказ выделения
  очередной текстуры при анимации оттенка `cg_door2`.
- [x] Переиспользовать временную текстуру CG и повторить маршрут: **map4 → map13**
  без отказа выделения, пик страниц текстур **4,90 МиБ** в захвате кандидата.
  Диагностические фрагменты map226 и map60 показали оба арта лампочки
  и белую вспышку. Полные титры map60 и проверка нового CSO открыты.
- [x] Запустить map60 с настоящего входа в событие выбора и локализовать
  зависание титров: после `cg_credits3` микшер ждёт `SceMediaEngineRpcWait`,
  игровой поток ждёт удерживаемый им семафор `OneShot audio`.
- [x] Проверить титры по двум перекрывающимся отрезкам через Ogg:
  первый дошёл до `cg_credits4`, второй — от команды 146 до `cg_end`
  и штатного возврата на рабочий стол. Непрерывный прогон из CSO открыт.
- [x] Проверить последовательные блоки на карте памяти PSP. Малый блок
  метаданных карты **23,88 → 13,69 мс**; большой CG-блок
  **55,21 → 86,46 мс**. Обычная упаковка пока сохранена.
- [x] Проверить тайлы внутри CG без снижения разрешения. Полосы LZ4
  сократили полный путь `cg_niko_in_bed_zoom` **47,53 → 30,35 мс**,
  рабочий RGBA-буфер **432 → 192 КиБ**, страница GE совпала побайтно.
  На `cg_door2` и `cg_lightbulb2` тайлы замедлили полную загрузку.
- [ ] Проверить тайловый кандидат `CG_TILES=1` непосредственно из CSO
  на PSP. Пока упаковка используется только для измеренного CG;
  в стандартном CSO она не включена.
- [x] Сравнить подготовку арта в SRAM и RAM на PSP. При одном чтении
  и полосах по 8 строк SRAM дала **26,33 → 25,82 мс** полной загрузки;
  сам переход на одно чтение в RAM дал **33,20 → 26,33 мс**.
  Пиксели совпали, отрисовка GE не ускорилась. Изменения остались в пробнике.
- [x] Проверить схему смены владельца EDRAM на физической PSP: снять
  игровой кадр в RAM, отдать освобождённую EDRAM арту, затем вернуть
  прежний снимок копией GE или отрисовать изменившуюся сцену.
  На подготовленном арте первый показ **33,37 → 16,69 мс**, отрисовка
  **28,62 → 4,47 мс**. Обратная копия успела за один vblank;
  прямое рисование снимка из RAM — за два.
- [x] Подключить перенос CG в EDRAM в игровом кандидате: прямой вывод
  OneShot оставляет один арт в EDRAM, при необходимости временно
  сохраняя игровую поверхность в RAM. При обычном рендере без места
  арт остаётся в RAM. Маршрут map2 → map188 → map2 проверен через
  HostFS; восстановление поверхности заняло **1,73 мс**.
- [ ] Проверить перенос CG из CSO, обе геометрии окна, полные сценовые
  переходы и подгрузку ресурсов до первого игрового кадра.
- [ ] Проверить кандидат настроек и пробуждения из CSO: кадр под меню
  сохраняется в окне и fullscreen, затемнение инструкции покрывает
  локализованный текст, `map1 → map2` проходит с ARK Extra RAM Default/Auto,
  а кнопка PS открывает системный диалог и возвращает в XMB.
- [ ] Проверить бюджет 32 МиБ физической памяти: запуск из CSO с
  Extra RAM Off, пробуждение, несколько переходов и выход по PS.
  Отдельно повторить с Auto. Лимит кучи 22 МиБ через HostFS используется
  как промежуточный тест игрового кода.
- [x] Собрать кандидат с линейной выборкой только для глифов обычных
  диалогов, снять русский и английский в окне и fullscreen. Фильтрация
  смягчает края; размер текста в окне остаётся мал, подбор метрик открыт.
- [x] Сравнить скалярный микшер и VFPU/SRAM на трёх дорожках игры:
  **1,609 → 0,661 мс** на 4096 отсчётов без изменения pitch,
  выходной PCM совпал. Полный сценарий игрового микшера со сменой pitch,
  подгрузкой и прослушиванием остаётся открытым.
- [x] Включить VFPU в штатном микшере PSP для стерео при шаге 1:1.
  Аппаратный пробник кода рантайма: **1,526 → 0,757 мс** на три
  голоса с упаковкой PCM, без расхождений. Отдельно проверены подгрузка,
  нечётные границы буферов и скалярный путь для других шагов и моно.
  SRAM остаётся экспериментом, для приёмки нужно прослушивание из CSO.
- [x] Локализовать затраты эффектов: в четырёх разделённых пробах
  map179 основной расход GE приходится на отрисовку маски (**54,55 мс**),
  а на map91 — на обновление акторов и коллизий (**67,31 мс**).
- [x] Проверить маршруты вывода при смещении и перекрытии окна,
  смене темы и `ru` → `en`. Медиана окна **50,05 мс**: работа до
  vblank уже выходит за два интервала дисплея. Полная проверка жеста
  перетаскивания и курсора по-прежнему нужна.
- [x] Снять короткий холодный и повторный map200 с CG между ними.
  На втором визите GC достигал **262 мс** за кадр, потолок RAM не установлен.
- [ ] Повторить сравнение CLUT с RGBA при одном значении гаммы и на
  одинаково прогретых ресурсах. Игровое переключение обеих веток проверено;
  в первом прогоне режимы дали одинаковый интервал показа.

## Проверка установленного релиза `780bd6de` — 8–9 декабря

- [x] Прочитать весь `ms0:/ISO/OneShot-PSP.cso` с карты и сверить SHA-256 с исходным образом. В обычном кандидате совпали все 4 742 игровых файла и XMB-аудио; изменились только `BOOT.BIN` и `EBOOT.BIN`.
- [x] Воспроизвести ошибку **после** значка над Нико на `map13`, с записью на Memory Stick. Исправить создание `backups` и пройти тот же маршрут: событие 43 записало профиль, Нико прошёл от `(16,16)` до `(22,16)`. Основные файлы прочитаны с карты и сверены с первыми резервными копиями.
- [x] В отдельном процессе на PSP [прочитать записанный `save.dat`](../../../results/hardware/20261208-release-780bd6de/door/hostfs-ms-fix-cold.log) и пройти шесть клеток. [Повтор двери](../../../results/hardware/20261208-release-780bd6de/door/hostfs-ms-fix-repeat.log) с существующими `backups`: checkpoint за 1,401 с, управление вернулось. Оба запуска — PRX через HostFS с профилем на `ms0:`; запуск из XMB проверяется отдельно.
- [x] Измерить исходную скорость в диагностическом маршруте: полноэкранный `map2` — 29,89 FPS, повторный `map200` — 15,97 FPS. В обеих сценах все зарегистрированные интервалы длиннее 25 мс. Приёмка 40 FPS по штатному маршруту остаётся открытой.
- [x] Сравнить пропуск повторной проверки безусловной страницы актора в отдельном PRX. На повторном `map200`, контроль → кандидат → контроль: **15,97 → 19,36 → 15,31 FPS**; p95 остаётся около 66,8 мс. В обычный CSO эксперимент не включён.
- [x] На PSP проверить нативную запись в существующий тестовый каталог без выбора слотов: две разные длины, перезапись одной карточки, побайтный [контроль из отдельного PRX](../../../results/hardware/20261208-release-780bd6de/slot/cold.log).
- [x] Для порога 40 FPS добавить в одиночный и сравнительный `runtime/report_perf.py` частоту по **среднему интервалу**, p95/p99 и долю строго `>25 мс`. Пройдены 8 тестов отчётчика; [отдельные захваты `map2` и повторного `map200`](../../../results/hardware/20261208-release-780bd6de/README.md) пересчитаны без объединения с первым входом. На повторном `map200` p99 — **83,48 → 83,47 → 83,44 мс**, во всех трёх проходах `239/239` дольше 25 мс. CPU-кандидат дал прибавку средней частоты, но не исправил длинные кадры.
- [x] Проверить однослотовый игровой CSO функционально: [миграция, дверь, холодная загрузка и повтор отказавшей записи в PPSSPP](../../../results/single-slot-ppsspp-f5bf5567/README.md). Это проверка поведения `f5bf5567…`, без оценки FPS и задержки записи настоящей карты.
- [ ] Первый открытый аппаратный шаг: **OneShot: Single Slot Test** на Memory Stick; [точный профиль и порядок запуска](2026-12-09-psp-single-slot.md#4-карточка-и-приёмка-из-xmb). Далее — захват `update` и `draw` длинных кадров на `map200`, штатный маршрут дом → Пустоши → Долина → Убежище → Башня/финал → Solstice, 10 минут непрерывной игры и 32 МиБ без Force MAX. Зафиксировать FPS, p95/p99 и долю `>25 мс` для каждой стационарной локации отдельно.

[Условия, логи, SHA-256 образов и открытые проверки](../../../results/hardware/20261208-release-780bd6de/README.md).

### Тестовый образ для прогона исправления автосохранения — 9 декабря 2026

| Этап | Что было до начала | Что изменилось и где | Проверка | PSP: до → после |
|---|---|---|---|---|
| Проверочная сборка, без изменений кода | Кандидат `retail-wagon-save-final` уже собирался и проверялся в PPSSPP; повторная запись на физической PSP оставалась открытой | Исходники не менялись. Новый образ собран в `build/psp-user-test-20261209/OneShot-PSP.cso`, штатный слот `OSHT00001` | `make -C exporters/psp umd BUILD=build/psp-user-test-20261209 PSPDEV="$HOME/pspdev" MAXCSO="$HOME/.local/bin/maxcso"`; 58 PSP-тестов, `make core-check` (exit 0, tcc fallback на cc) и `make psp-check` прошли. Содержимое 4 958 файлов ISO совпадает с предыдущим кандидатом; `dist/` не менялся | Не измерено. Нужен запуск этого CSO из XMB на PSP: повторная запись у вагона, холодная загрузка и возврат управления |

SHA-256 CSO: `337127e3768546b9d8b410f205e80b8d27930b8cee9cfa1c49fd342fd73cb6be`. Перед прогоном сохранить копию всей папки `PSP/SAVEDATA/OSHT00001` и восстановить её после теста, чтобы не затронуть единственный пользовательский сейв.

## Priority summary

1. Instrument and measure real PSP; stop guessing from PPSSPP.
2. Fix resource-time accounting and memory safety.
3. Cut vertex data and solid draw fragmentation.
4. Remove per-target synchronous waits while preserving GE hazards.
5. Remove repeated coordinate/state work.
6. Make windowed cache correct and truly event-driven.
7. Only then attack measured map/GC CPU costs.
8. Reduce texture bytes by category, never by lowering protected resolution.
9. Accept or reject each stage using physical-PSP frame pacing, then build the clean release.
