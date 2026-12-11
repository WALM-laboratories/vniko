.DEFAULT_GOAL := probe
.DELETE_ON_ERROR:

PSP_PERF ?= 0
PSP_BENCHMARK ?= 0
SLOT_TEST ?= 0
PROFILE ?= 0
CG_TILES ?= 0

ifeq ($(PSP_PERF),1)
VARIANT := profile
ISO_NAME := OneShot-PSP-profile.cso
PSP_PERF_CFLAGS := -DPSP_PERF=1 -DPSP_BUILD_ID=\"profile\"
else
VARIANT :=
ISO_NAME := OneShot-PSP.cso
PSP_PERF_CFLAGS := -DPSP_PERF=0 -DPSP_BUILD_ID=\"release\"
endif
ifeq ($(PSP_BENCHMARK),1)
VARIANT := benchmark$(if $(filter 1,$(PSP_PERF)),,-no-perf)
ISO_NAME := OneShot-PSP-benchmark.cso
BENCHMARK_INPUTS := runtime/benchmark_psp.v tools/adapt_benchmark.py
endif
ifeq ($(SLOT_TEST),1)
VARIANT := single-slot$(addprefix -,$(VARIANT))
ifeq ($(PSP_BENCHMARK),0)
ISO_NAME := OneShot-Single-Slot.cso
endif
DISC_ID := OSQT00011
UMD_ID := OSQT-00011
else
DISC_ID := OSHT00001
UMD_ID := OSHT-00001
endif
ifeq ($(CG_TILES),1)
CG_TILE_SUFFIX := -cg-tiles
VARIANT := $(or $(VARIANT),release)$(CG_TILE_SUFFIX)
CG_TILE_LIBS := -llz4
CG_TILE_TOOL := tools/pack_cg_tiles.py
CG_TILE_CHECK := lz4
endif

# Keep the release cache at build/ and give each test configuration its own subtree.
BUILD ?= build
ifneq ($(VARIANT),)
ifneq ($(filter $(abspath build),$(abspath $(BUILD)) $(realpath $(BUILD))),)
override BUILD := build/$(VARIANT)
endif
endif
CG_BUILD_PATHS := $(abspath $(BUILD)) $(realpath $(BUILD))
ifeq ($(CG_TILES),1)
ifeq ($(filter %-cg-tiles,$(abspath $(BUILD))),)
override BUILD := $(if $(filter %/ %/. %/..,$(BUILD)),$(abspath $(BUILD)),$(BUILD))-cg-tiles
endif
else ifneq ($(filter %-cg-tiles,$(CG_BUILD_PATHS)),)
$(error BUILD=$(BUILD) is reserved for CG_TILES=1)
endif

V ?= ../../v_linux/v/vnew
HOST_CC ?= cc
PYTHON ?= python3
MAXCSO ?= maxcso
FFMPEG ?= ffmpeg
GAME ?= ../../../game
PSP_TOOLS := $(if $(strip $(PSPDEV)),$(PSPDEV)/bin/)
PSP_CONFIG := $(PSP_TOOLS)psp-config
PSP_CC := $(PSP_TOOLS)psp-gcc
PSPSDK := $(shell "$(PSP_CONFIG)" --pspsdk-path 2>/dev/null)
PROBE := $(BUILD)/probe
RENDER_PROBE := $(BUILD)/render-probe
PREVIEW := $(BUILD)/preview
BOOT := $(BUILD)/boot
UMD := $(BUILD)/umd
# Only the standard release publishes to dist by default. Test CSOs are ready in BUILD.
DIST_ISO ?= $(if $(filter $(abspath build),$(abspath $(BUILD))),dist/ISO,$(BUILD))
PSP_CONTENT := $(UMD)/content
MAP_BACKGROUNDS := $(UMD)/mapbg
MAP_BACKGROUND_V := runtime/map_background_index_psp.v runtime/map_background_psp.v
CG_TILE_ASSET := $(if $(CG_TILE_SUFFIX),$(PSP_CONTENT)/pictures/cg_niko_in_bed_zoom.xnb.ptl4)
ME_MUSIC := $(BUILD)/music-me
PSP_GAME := $(BUILD)/PSP/GAME/OneShot
PSP_IMAGE := $(BUILD)/OneShot-PSP.img
PSPLINK_DIR := tools/psplink
PSP_PULL_DEST ?=
PSP_PULL_PATTERN ?= perf-*.csv,boot.log,render-probe.log
PSP_CSO := $(BUILD)/$(ISO_NAME)
DIST_CSO := $(DIST_ISO)/$(ISO_NAME)
PROJECT := ../..
LINUX_SRC := ../linux_sdl2/src
ATLAS := $(GAME)/content/tilesets/start.xnb
V_THIRDPARTY := $(dir $(abspath $(V)))thirdparty
V_GC := $(V_THIRDPARTY)/libgc
V_CJSON := $(V_THIRDPARTY)/cJSON
CORE_SRC := $(shell find $(PROJECT)/core -name '*.v' ! -name '*_test.v')
PSP_CFLAGS := -Os -I"$(PSPSDK)/include" $(PSP_PERF_CFLAGS) -DPSP_CG_TILES=$(if $(CG_TILE_SUFFIX),1,0) -DPSP_BENCHMARK=$(PSP_BENCHMARK) -DPSP_SAVE_ID=\"$(DISC_ID)\" -DPSP_SLOT_TEST=$(SLOT_TEST)
# The probe always reports counters, even when packaging a release CSO.
PSP_PROBE_CFLAGS := $(filter-out -DPSP_PERF=1,$(filter-out -DPSP_PERF=0,$(PSP_CFLAGS))) -DPSP_PERF=1
PSP_PRX_FLAGS = -specs="$(PSPSDK)/lib/prxspecs" \
	-Wl,-q,-zmax-page-size=128 -T"$(PSPSDK)/lib/linkfile.prx" -L"$(PSPSDK)/lib"
PSP_GUI_LIBS := -lpspgu -lpspge -lpspdisplay

.PHONY: probe probe-assets preview boot memory-stick memory-stick-image umd umd-profile psp-profile psp-deploy psp-pull psp-shell psp-psplink psp-psplink-deploy render-probe test-report-perf test-psp-pull check-sdk check-boot check-image check-umd check-psplink
probe: $(PROBE)/EBOOT.PBP

probe-assets: probe $(PROBE)/start.rgba

preview: $(PREVIEW)/EBOOT.PBP

boot: $(BOOT)/EBOOT.PBP

memory-stick: $(BOOT)/EBOOT.PBP $(ME_MUSIC) $(MAP_BACKGROUNDS)
	mkdir -p "$(PSP_GAME)/game"
	cp -RL "$(GAME)/content" "$(GAME)/gamedata" "$(PSP_GAME)/game/"
	cp -R "$(MAP_BACKGROUNDS)" "$(PSP_GAME)/game/"
	cp -R "$(ME_MUSIC)" "$(PSP_GAME)/game/gamedata/"
	cp "$(BOOT)/EBOOT.PBP" "$(PSP_GAME)/EBOOT.PBP"

umd: check-umd
	$(MAKE) "$(DIST_CSO)"

# Profile build: same sources, -DPSP_PERF=1 and a separate build tree/CSO.
psp-profile:
	$(MAKE) PSP_PERF=1 umd

.PHONY: psp-benchmark
psp-benchmark:
	$(MAKE) PSP_PERF=1 PSP_BENCHMARK=1 umd

# Copy a built CSO to a mounted PSP. PROFILE=1 selects the profiler build.
psp-deploy:
ifeq ($(PROFILE),1)
	$(MAKE) PROFILE=0 PSP_PERF=1 psp-deploy
else
	@test -n "$(PSP_MOUNT)" || { echo 'PSP_MOUNT=/absolute/path/to/PSP is required' >&2; exit 1; }
	@case "$(PSP_MOUNT)" in /*) ;; *) echo 'PSP_MOUNT must be an absolute path' >&2; exit 1;; esac
	@test -d "$(PSP_MOUNT)" || { echo "PSP_MOUNT does not exist: $(PSP_MOUNT)" >&2; exit 1; }
	$(MAKE) "$(DIST_CSO)"
	mkdir -p "$(PSP_MOUNT)/ISO"
	cp -- "$(DIST_CSO)" "$(PSP_MOUNT)/ISO/"
	@echo "Copied $(DIST_CSO) -> $(PSP_MOUNT)/ISO/"
endif

# PSPLINK launcher and USBHostFS modules for copying logs without a card reader.
# The launcher is prebuilt from pspdev/psplinkusb 609e014 for PSP-3000 on ARK.
check-psplink:
	@set -eu; \
	for file in EBOOT.PBP psplink.prx usbhostfs.prx psplink_user.prx psplink.ini; do \
		if [ ! -f "$(PSPLINK_DIR)/$$file" ]; then \
			echo "Missing PSPLINK file: $(PSPLINK_DIR)/$$file" >&2; \
			exit 1; \
		fi; \
	done
	@echo "PSPLINK files found in $(PSPLINK_DIR)."

psp-psplink: check-psplink
	@echo "PSPLINK launcher: $(abspath $(PSPLINK_DIR))"
	@echo "Install with: make psp-psplink PSP_MOUNT=/absolute/path/to/PSP"

psp-psplink-deploy: check-psplink
	@test -n "$(PSP_MOUNT)" || { echo 'PSP_MOUNT=/absolute/path/to/PSP is required' >&2; exit 1; }
	@case "$(PSP_MOUNT)" in /*) ;; *) echo 'PSP_MOUNT must be an absolute path' >&2; exit 1;; esac
	@test -d "$(PSP_MOUNT)" || { echo "PSP_MOUNT does not exist: $(PSP_MOUNT)" >&2; exit 1; }
	mkdir -p "$(PSP_MOUNT)/PSP/GAME/PSPLINK"
	cp -- "$(PSPLINK_DIR)/EBOOT.PBP" "$(PSPLINK_DIR)/psplink.prx" \
		"$(PSPLINK_DIR)/usbhostfs.prx" "$(PSPLINK_DIR)/psplink_user.prx" \
		"$(PSPLINK_DIR)/psplink.ini" "$(PSP_MOUNT)/PSP/GAME/PSPLINK/"
	@echo "Copied PSPLINK -> $(PSP_MOUNT)/PSP/GAME/PSPLINK/"

psp-pull:
	"$(PYTHON)" tools/psp_pull.py \
		$(if $(strip $(PSP_PULL_DEST)),--dest "$(PSP_PULL_DEST)",) \
		$(if $(strip $(PSP_PULL_PATTERN)),--pattern "$(PSP_PULL_PATTERN)",)

psp-shell:
	"$(PYTHON)" tools/psp_pull.py --shell

test-psp-pull:
	"$(PYTHON)" -m unittest discover -s tests -p 'test_psp_pull.py' -v

memory-stick-image: check-image
	$(MAKE) memory-stick
	@set -eu; \
	image=$$(mktemp "$(PSP_IMAGE).XXXXXX"); \
	trap 'rm -f -- "$$image"' EXIT; \
	truncate -s 2G "$$image"; \
	mkfs.fat -F 32 -n ONESHOT "$$image"; \
	mmd -i "$$image" ::/PSP ::/PSP/GAME ::/PSP/GAME/OneShot ::/PSP/GAME/OneShot/game; \
	mcopy -i "$$image" "$(BOOT)/EBOOT.PBP" ::/PSP/GAME/OneShot/; \
		mcopy -s -i "$$image" "$(GAME)/content" "$(GAME)/gamedata" ::/PSP/GAME/OneShot/game/; \
		mcopy -s -i "$$image" "$(MAP_BACKGROUNDS)" ::/PSP/GAME/OneShot/game/; \
	mcopy -s -i "$$image" "$(ME_MUSIC)" ::/PSP/GAME/OneShot/game/gamedata/; \
	mv -f -- "$$image" "$(PSP_IMAGE)"
	@echo "PSP Memory Stick image: $(PSP_IMAGE)"

check-umd: check-boot
	@missing=0; \
	for tool in "$(MAXCSO)" "$(FFMPEG)"; do \
		if ! command -v "$$tool" >/dev/null 2>&1; then \
			echo "Missing executable: $$tool" >&2; missing=1; \
		fi; \
	done; \
	test "$$missing" -eq 0
	@echo "PSP CSO tools found."

check-image: check-boot
	@missing=0; \
	for tool in mkfs.fat mcopy mmd truncate mktemp; do \
		if ! command -v "$$tool" >/dev/null 2>&1; then \
			echo "Missing executable: $$tool" >&2; missing=1; \
		fi; \
	done; \
	test "$$missing" -eq 0
	@echo "PSP FAT32 image tools found."

check-boot:
	@missing=0; \
	for tool in "$(PSP_CONFIG)" "$(PSP_CC)" "$(PSP_TOOLS)psp-fixup-imports" \
		"$(PSP_TOOLS)psp-prxgen" "$(PSP_TOOLS)mksfoex" "$(PSP_TOOLS)pack-pbp" \
		"$(V)" "$(PYTHON)"; do \
		if ! command -v "$$tool" >/dev/null 2>&1; then \
			echo "Missing executable: $$tool" >&2; missing=1; \
		fi; \
	done; \
	if [ -z "$(PSPSDK)" ] || [ ! -f "$(PSPSDK)/lib/prxspecs" ]; then \
		echo 'PSPDEV SDK not found: set PSPDEV or add its bin directory to PATH.' >&2; missing=1; \
	fi; \
	for library in vorbisfile vorbis ogg pspmp3 psputility $(CG_TILE_CHECK); do \
		path=$$("$(PSP_CC)" -print-file-name=lib$$library.a); \
		if [ ! -f "$$path" ] && [ ! -f "$(PSPSDK)/lib/lib$$library.a" ]; then \
			echo "Missing PSP library: lib$$library.a" >&2; missing=1; \
		fi; \
	done; \
	if command -v "$(PYTHON)" >/dev/null 2>&1 && \
		! "$(PYTHON)" -c 'from PIL import Image, ImageOps, features; assert features.check("webp")' >/dev/null 2>&1; then \
		echo 'Python needs Pillow with WebP support.' >&2; missing=1; \
	fi; \
	for asset in logo.png background.png prophecy-xmb.at3 tower-save.at3 "$(GAME)/content/intro/walm.webp" \
		"$(GAME)/content/intro/walm.wav" "$(GAME)/gamedata/music/Phosphor_dark.ogg" \
		"$(GAME)/gamedata/maps/map2.tmx"; do \
		if [ ! -r "$$asset" ]; then \
			echo "Missing asset: $$asset" >&2; missing=1; \
		fi; \
	done; \
	test "$$missing" -eq 0
	@echo "PSP build dependencies and input files found."

check-sdk:
	@test -n "$(PSPSDK)" && command -v "$(PSP_CC)" >/dev/null || { \
		echo 'PSPDEV is required: set PSPDEV to its installation directory or put its bin/ in PATH.' >&2; \
		exit 1; \
	}

$(PROBE) $(RENDER_PROBE) $(PREVIEW) $(BOOT) $(UMD):
	mkdir -p "$@"

$(PROBE)/composition.o: tests/composition.c compositor.h Makefile | check-sdk $(PROBE)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Werror -I. -c "$<" -o "$@"

$(PROBE)/compositor.o: compositor.c compositor.h Makefile | check-sdk $(PROBE)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Werror -c "$<" -o "$@"

$(PROBE)/composition.elf: $(PROBE)/composition.o $(PROBE)/compositor.o Makefile
	"$(PSP_CC)" $(PSP_PRX_FLAGS) $(filter %.o,$^) "$(PSPSDK)/lib/prxexports.o" $(PSP_GUI_LIBS) -o "$@"
	"$(PSP_TOOLS)psp-fixup-imports" "$@"

$(PROBE)/composition.prx: $(PROBE)/composition.elf
	"$(PSP_TOOLS)psp-prxgen" "$<" "$@"

$(PROBE)/PARAM.SFO: Makefile | check-sdk $(PROBE)
	"$(PSP_TOOLS)mksfoex" -d MEMSIZE=1 'OneShot PSP Graphics Probe' "$@"

$(PROBE)/EBOOT.PBP: $(PROBE)/PARAM.SFO $(PROBE)/composition.prx
	"$(PSP_TOOLS)pack-pbp" "$@" "$<" NULL NULL NULL NULL NULL "$(PROBE)/composition.prx" NULL

$(PROBE)/prepare-atlas: tests/prepare_atlas.v $(LINUX_SRC)/xnb.v $(LINUX_SRC)/xnb_lzx.v Makefile | $(PROBE)
	mkdir -p "$(PROBE)/atlas-v"
	cp $(filter %.v,$^) "$(PROBE)/atlas-v/"
	"$(V)" -cc "$(HOST_CC)" -o "$@" "$(PROBE)/atlas-v"

$(PROBE)/start.rgba: $(ATLAS) $(PROBE)/prepare-atlas
	"$(PROBE)/prepare-atlas" "$<" "$@"

# Production render probe: links runtime/psp_render.c and runtime/sdl_psp.c,
# never tests/compositor.c. The test file supplies GC/perf stubs.
$(RENDER_PROBE)/render_probe.o: tests/render_probe.c runtime/psp_render.h Makefile | check-sdk $(RENDER_PROBE)
	"$(PSP_CC)" $(PSP_PROBE_CFLAGS) -Wall -Wextra -Werror -Iruntime -c "$<" -o "$@"

$(RENDER_PROBE)/psp_render.o: runtime/psp_render.c runtime/psp_render.h runtime/psp_trace.h Makefile | check-sdk $(RENDER_PROBE)
	"$(PSP_CC)" $(PSP_PROBE_CFLAGS) -Wall -Wextra -Iruntime -I"$(V_GC)/include" -c "$<" -o "$@"

$(RENDER_PROBE)/sdl_psp.o: runtime/sdl_psp.c runtime/psp_render.h runtime/psp_perf.h runtime/render_math.h runtime/SDL2/SDL.h Makefile | check-sdk $(RENDER_PROBE)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Iruntime -c "$<" -o "$@"

$(RENDER_PROBE)/render_math.o $(BOOT)/render_math.o: runtime/render_math.c runtime/render_math.h Makefile | check-sdk
	mkdir -p "$(@D)"
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Werror -c "$<" -o "$@"

$(RENDER_PROBE)/gc-allegrex.inc: $(V_GC)/gc.c runtime/adapt_v_c.py | $(RENDER_PROBE)
	"$(PYTHON)" runtime/adapt_v_c.py gc "$<" "$@"

$(RENDER_PROBE)/gc.o: runtime/gc_psp.c $(RENDER_PROBE)/gc-allegrex.inc runtime/psp_trace.h Makefile | check-sdk
	"$(PSP_CC)" $(PSP_CFLAGS) -I"$(V_GC)/include" -I"$(RENDER_PROBE)" -c "$<" -o "$@"

$(RENDER_PROBE)/psp_trace.o: runtime/psp_trace.c runtime/psp_trace.h Makefile | check-sdk $(RENDER_PROBE)
	"$(PSP_CC)" $(PSP_PROBE_CFLAGS) -Wall -Wextra -c "$<" -o "$@"

$(RENDER_PROBE)/render-probe.elf: $(RENDER_PROBE)/render_probe.o $(RENDER_PROBE)/psp_render.o $(RENDER_PROBE)/sdl_psp.o $(RENDER_PROBE)/render_math.o $(RENDER_PROBE)/gc.o $(RENDER_PROBE)/psp_trace.o Makefile
	"$(PSP_CC)" $(PSP_PRX_FLAGS) $(filter %.o,$^) "$(PSPSDK)/lib/prxexports.o" \
		-Wl,--wrap=GC_malloc_atomic_uncollectable \
		-lpspgu -lpspge -lpspdisplay -lpspctrl -lpspdebug -lpsppower $(CG_TILE_LIBS) -lm -o "$@"
	"$(PSP_TOOLS)psp-fixup-imports" "$@"

$(RENDER_PROBE)/render-probe.prx: $(RENDER_PROBE)/render-probe.elf
	"$(PSP_TOOLS)psp-prxgen" "$<" "$@"

$(RENDER_PROBE)/PARAM.SFO: Makefile | check-sdk $(RENDER_PROBE)
	"$(PSP_TOOLS)mksfoex" -d MEMSIZE=1 'OneShot PSP Render Probe' "$@"

$(RENDER_PROBE)/EBOOT.PBP: $(RENDER_PROBE)/PARAM.SFO $(RENDER_PROBE)/render-probe.prx
	"$(PSP_TOOLS)pack-pbp" "$@" "$<" NULL NULL NULL NULL NULL "$(RENDER_PROBE)/render-probe.prx" NULL

render-probe: $(RENDER_PROBE)/EBOOT.PBP

test-report-perf:
	"$(PYTHON)" -m unittest discover -s tests -p 'test_report_perf.py' -v

.PHONY: test-render-math test-psp-v
test-render-math:
	@set -eu; \
	mkdir -p "$(BUILD)"; \
	"$(HOST_CC)" -std=c99 -O2 -Wall -Wextra -Werror -Iruntime \
		tests/test_render_math.c runtime/render_math.c -lm -o "$(BUILD)/test-render-math"; \
	"$(BUILD)/test-render-math"

test-psp-v:
	@set -eu; \
	mkdir -p "$(abspath $(BUILD))"; \
	work=$$(mktemp -d "$(abspath $(BUILD))/tile-parity.XXXXXX"); \
	trap 'rm -f -- "$$work/"*.v; rmdir "$$work"' EXIT; \
	cp tests/map_background_index_test.v runtime/map_background_index_psp.v tests/tile_draw_parity_test.v tests/desktop_cache_test.v tests/title_frame_test.v tests/window_scale_test.v tests/map_event_stream_test.v \
		tests/transition_mask_test.v runtime/xnb_psp.v runtime/xnb_lzx_psp.v runtime/texture_resolver_psp.v \
		runtime/game_map_draw_psp.v runtime/desktop_cache_psp.v runtime/title_frame_psp.v \
		runtime/window_scale_psp.v runtime/map_event_stream_psp.v "$$work/"; \
	cd "$(PROJECT)" && "$(abspath $(V))" -cc "$(HOST_CC)" test "$$work"

$(PREVIEW)/v-linux.c: preview/main.v $(LINUX_SRC)/xnb.v $(CORE_SRC) $(V) Makefile | check-sdk $(PREVIEW)
	mkdir -p "$(PREVIEW)/vsrc"
	cp preview/main.v "$(LINUX_SRC)/xnb.v" "$(PREVIEW)/vsrc/"
	cd "$(PROJECT)" && "$(abspath $(V))" -arch arm -gc boehm -d no_gc_threads -no-closures \
		-d no_backtrace -d no_gettid -o "$(abspath $@)" "$(abspath $(PREVIEW)/vsrc)"

$(PREVIEW)/v-psp.c: $(PREVIEW)/v-linux.c runtime/adapt_v_c.py
	"$(PYTHON)" runtime/adapt_v_c.py runtime "$<" "$@"

$(PREVIEW)/gc-allegrex.inc: $(V_GC)/gc.c runtime/adapt_v_c.py | $(PREVIEW)
	"$(PYTHON)" runtime/adapt_v_c.py gc "$<" "$@"

$(PREVIEW)/v-psp.o: $(PREVIEW)/v-psp.c preview/host.h compositor.h | check-sdk
	"$(PSP_CC)" $(PSP_CFLAGS) -ffunction-sections -fdata-sections -I. -Ipreview \
		-I"$(V_CJSON)" -I"$(V_GC)/include" -Dmain=oneshot_psp_main -c "$<" -o "$@"

$(PREVIEW)/gc.o: runtime/gc_psp.c $(PREVIEW)/gc-allegrex.inc runtime/psp_trace.h Makefile | check-sdk
	"$(PSP_CC)" $(PSP_CFLAGS) -I"$(V_GC)/include" -I"$(PREVIEW)" -c "$<" -o "$@"

$(PREVIEW)/cJSON.o: $(V_CJSON)/cJSON.c $(V_CJSON)/cJSON.h Makefile | check-sdk $(PREVIEW)
	"$(PSP_CC)" $(PSP_CFLAGS) -ffunction-sections -fdata-sections -c "$<" -o "$@"

$(PREVIEW)/host.o: preview/host.c preview/host.h compositor.h Makefile | check-sdk $(PREVIEW)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Werror -I. -c "$<" -o "$@"

$(PREVIEW)/preview.elf: $(PREVIEW)/v-psp.o $(PREVIEW)/gc.o $(PREVIEW)/psp_trace.o $(PREVIEW)/cJSON.o $(PREVIEW)/host.o $(PROBE)/compositor.o Makefile
	"$(PSP_CC)" $(PSP_PRX_FLAGS) -Wl,--gc-sections $(filter %.o,$^) "$(PSPSDK)/lib/prxexports.o" \
		$(PSP_GUI_LIBS) -lpspctrl -lpspdebug -lm -o "$@"
	"$(PSP_TOOLS)psp-fixup-imports" "$@"

$(PREVIEW)/preview.prx: $(PREVIEW)/preview.elf
	"$(PSP_TOOLS)psp-prxgen" "$<" "$@"

$(PREVIEW)/PARAM.SFO: Makefile | check-sdk $(PREVIEW)
	"$(PSP_TOOLS)mksfoex" -d MEMSIZE=1 'OneShot PSP Map Preview' "$@"

$(PREVIEW)/EBOOT.PBP: $(PREVIEW)/PARAM.SFO $(PREVIEW)/preview.prx
	"$(PSP_TOOLS)pack-pbp" "$@" "$<" NULL NULL NULL NULL NULL "$(PREVIEW)/preview.prx" NULL

# Boot milestone: the unchanged GNU/Linux exporter sources plus a PSP SDL
# surface and silent audio backend. Only this build copy is adapted.
BOOT_LINUX_SRC := $(shell find $(LINUX_SRC) -maxdepth 1 -name '*.v' ! -name '*_test.v')
BOOT_VSRC := $(BOOT)/vsrc
PROFILE_VSRC := $(addprefix runtime/,profile_snapshot_psp.v profile_transaction_psp.v profile_import_psp.v profile_migration_psp.v profile_io_psp.v profile_game_psp.v)

$(BOOT_VSRC)/.stamp: $(BOOT_LINUX_SRC) $(PROFILE_VSRC) $(MAP_BACKGROUND_V) runtime/adapt_profile.py runtime/openal_psp/player.v runtime/walm_psp.v runtime/xnb_lzx_psp.v runtime/texture_resolver_psp.v runtime/xnb_psp.v runtime/wme_view_psp.v runtime/wme_splash_psp.v runtime/game_perf_psp.v runtime/game_map_draw_psp.v runtime/desktop_cache_psp.v runtime/title_frame_psp.v runtime/window_scale_psp.v runtime/map_event_stream_psp.v runtime/adapt_texture_sources.py runtime/adapt_v_c.py $(BENCHMARK_INPUTS) Makefile | $(BOOT)
	rm -rf "$(BOOT_VSRC)"
	mkdir -p "$(BOOT_VSRC)/exporters/linux_sdl2/openal"
	cp $(BOOT_LINUX_SRC) "$(BOOT_VSRC)/"
	cp $(PROFILE_VSRC) "$(BOOT_VSRC)/"
	cp runtime/openal_psp/player.v "$(BOOT_VSRC)/exporters/linux_sdl2/openal/player.v"
	cp runtime/walm_psp.v "$(BOOT_VSRC)/walm_intro.c.v"
	cp runtime/xnb_lzx_psp.v "$(BOOT_VSRC)/xnb_lzx.v"
	cp runtime/xnb_psp.v "$(BOOT_VSRC)/xnb.v"
	cp runtime/texture_resolver_psp.v "$(BOOT_VSRC)/texture_resolver.v"
	cp runtime/wme_view_psp.v "$(BOOT_VSRC)/wme_view.v"
	cp runtime/wme_splash_psp.v "$(BOOT_VSRC)/wme_splash.v"
	cp runtime/game_perf_psp.v "$(BOOT_VSRC)/game_perf.v"
	cp $(MAP_BACKGROUND_V) runtime/game_map_draw_psp.v runtime/desktop_cache_psp.v runtime/title_frame_psp.v \
		runtime/window_scale_psp.v runtime/map_event_stream_psp.v "$(BOOT_VSRC)/"
	"$(PYTHON)" runtime/adapt_texture_sources.py "$(BOOT_VSRC)"
ifeq ($(PSP_BENCHMARK),1)
	"$(PYTHON)" tools/adapt_benchmark.py "$(BOOT_VSRC)"
endif
	touch "$@"

$(BOOT)/v-linux.c: $(BOOT_VSRC)/.stamp $(V) | check-sdk $(BOOT)
	cd "$(PROJECT)" && "$(abspath $(V))" -arch arm -gc boehm -d no_gc_threads -no-closures \
		-path "$(abspath $(BOOT_VSRC))|$(abspath $(PROJECT))|@vlib|@vmodules" \
		-d no_backtrace -d no_gettid -o "$(abspath $@)" "$(abspath $(BOOT_VSRC))"

$(BOOT)/v-psp.c: $(BOOT)/v-linux.c runtime/adapt_v_c.py Makefile
	"$(PYTHON)" runtime/adapt_v_c.py boot "$<" "$@"

# Match V's compiler flags: generated option/result values alias their payload.
$(BOOT)/v-psp.o: $(BOOT)/v-psp.c runtime/SDL2/SDL.h runtime/game_audio_psp.h runtime/psp_trace.h runtime/psp_savedata.h runtime/profile_archive.h Makefile | check-sdk
	"$(PSP_CC)" $(PSP_CFLAGS) -fno-strict-aliasing -ffunction-sections -fdata-sections -I. -Iruntime \
		-I"$(V_CJSON)" -I"$(V_GC)/include" -Dmain=oneshot_psp_main -c "$<" -o "$@"

$(BOOT)/gc-allegrex.inc: $(V_GC)/gc.c runtime/adapt_v_c.py | $(BOOT)
	"$(PYTHON)" runtime/adapt_v_c.py gc "$<" "$@"

$(BOOT)/gc.o: runtime/gc_psp.c $(BOOT)/gc-allegrex.inc runtime/psp_trace.h Makefile | check-sdk
	"$(PSP_CC)" $(PSP_CFLAGS) -I"$(V_GC)/include" -I"$(BOOT)" -c "$<" -o "$@"

$(BOOT)/cJSON.o: $(V_CJSON)/cJSON.c $(V_CJSON)/cJSON.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -ffunction-sections -fdata-sections -c "$<" -o "$@"

$(BOOT)/psp_render.o: runtime/psp_render.c runtime/psp_render.h runtime/psp_trace.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -I. -I"$(V_GC)/include" -c "$<" -o "$@"

$(BOOT)/psp_perf.o: runtime/psp_perf.c runtime/psp_perf.h runtime/psp_render.h runtime/game_audio_psp.h runtime/psp_trace.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Iruntime -I"$(V_GC)/include" -c "$<" -o "$@"

$(BOOT)/psp_trace.o $(PREVIEW)/psp_trace.o: runtime/psp_trace.c runtime/psp_trace.h Makefile | check-sdk
	mkdir -p "$(@D)"
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -c "$<" -o "$@"

$(BOOT)/sdl_psp.o: runtime/sdl_psp.c runtime/psp_render.h runtime/psp_perf.h runtime/render_math.h runtime/SDL2/SDL.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Iruntime -c "$<" -o "$@"

$(BOOT)/psp_savedata.o: runtime/psp_savedata.c runtime/psp_savedata.h runtime/profile_archive.h runtime/psp_render.h runtime/SDL2/SDL.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Werror -Iruntime -c "$<" -o "$@"

$(BOOT)/profile_archive.o: runtime/profile_archive.c runtime/profile_archive.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Werror -c "$<" -o "$@"

$(BOOT)/host.o: boot/host.c runtime/SDL2/SDL.h runtime/psp_savedata.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Iruntime -c "$<" -o "$@"

$(BOOT)/walm.bin: $(GAME)/content/intro/walm.webp runtime/prepare_walm.py Makefile | check-sdk $(BOOT)
	"$(PYTHON)" runtime/prepare_walm.py "$<" "$@"

$(BOOT)/walm.pcm: $(GAME)/content/intro/walm.wav runtime/prepare_walm.py Makefile | $(BOOT)
	"$(PYTHON)" runtime/prepare_walm.py --audio "$<" "$@"

$(BOOT)/walm_data.o: runtime/walm_data.S $(BOOT)/walm.bin $(BOOT)/walm.pcm Makefile | check-sdk
	"$(PSP_CC)" $(PSP_CFLAGS) -Wa,-I,"$(abspath $(BOOT))" -c "$<" -o "$@"

$(BOOT)/walm_psp.o: runtime/walm_psp.c runtime/SDL2/SDL.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -Iruntime -c "$<" -o "$@"

$(BOOT)/game_audio_psp.o: runtime/game_audio_psp.c runtime/game_audio_psp.h runtime/music_me_psp.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -c "$<" -o "$@"

$(BOOT)/music_me_psp.o: runtime/music_me_psp.c runtime/music_me_psp.h Makefile | check-sdk $(BOOT)
	"$(PSP_CC)" $(PSP_CFLAGS) -Wall -Wextra -c "$<" -o "$@"

$(BOOT)/boot.elf: $(BOOT)/host.o $(BOOT)/psp_savedata.o $(BOOT)/profile_archive.o $(BOOT)/v-psp.o $(BOOT)/gc.o $(BOOT)/cJSON.o \
		$(BOOT)/psp_render.o $(BOOT)/sdl_psp.o $(BOOT)/render_math.o $(BOOT)/psp_perf.o $(BOOT)/psp_trace.o $(BOOT)/walm_psp.o $(BOOT)/walm_data.o $(BOOT)/game_audio_psp.o $(BOOT)/music_me_psp.o Makefile
	# Pull newlib's utility import with the decoder imports, before libpsppower.
	"$(PSP_CC)" $(PSP_PRX_FLAGS) -Wl,--gc-sections $(filter %.o,$^) "$(PSPSDK)/lib/prxexports.o" \
		$(PSP_GUI_LIBS) -lpspctrl -lpspdebug -lpspaudio -lpspmp3 \
		-Wl,-u,sceUtilityGetSystemParamInt -lpsputility -lpsppower -lvorbisfile -lvorbis -logg $(CG_TILE_LIBS) -lm -o "$@"
	"$(PSP_TOOLS)psp-fixup-imports" "$@"

$(BOOT)/boot.prx: $(BOOT)/boot.elf
	"$(PSP_TOOLS)psp-prxgen" "$<" "$@"

$(BOOT)/PARAM.SFO: Makefile | check-sdk $(BOOT)
	"$(PSP_TOOLS)mksfoex" -d MEMSIZE=1 'OneShot: World Machine Edition' "$@"

$(BOOT)/ICON0.PNG: logo.png runtime/prepare_xmb_image.py | $(BOOT)
	"$(PYTHON)" runtime/prepare_xmb_image.py "$<" "$@" icon

$(BOOT)/PIC1.PNG: background.png runtime/prepare_xmb_image.py | $(BOOT)
	"$(PYTHON)" runtime/prepare_xmb_image.py "$<" "$@" background

# SND0 must be ATRAC3+ (WAVE_FORMAT_EXTENSIBLE + Sony GUID), not plain
# ATRAC3.  The checked-in stream is "The Prophecy" at the in-game pitch
# (50%), trimmed to start at 0:06 of playback. The 12-second loop at
# 320 kbps stays below the 500 KB XMB limit.
$(BOOT)/prophecy-xmb.at3: prophecy-xmb.at3 Makefile | $(BOOT)
	cp -- "$<" "$@"

$(BOOT)/EBOOT.PBP: $(BOOT)/PARAM.SFO $(BOOT)/boot.prx $(BOOT)/ICON0.PNG $(BOOT)/PIC1.PNG $(BOOT)/prophecy-xmb.at3
	"$(PSP_TOOLS)pack-pbp" "$@" "$<" "$(BOOT)/ICON0.PNG" NULL NULL \
		"$(BOOT)/PIC1.PNG" "$(BOOT)/prophecy-xmb.at3" "$(BOOT)/boot.prx" NULL

$(UMD)/PARAM.SFO: Makefile | check-sdk $(UMD)
	"$(PSP_TOOLS)mksfoex" -d MEMSIZE=1 -s CATEGORY=UG -s DISC_ID=$(DISC_ID) \
		-s DISC_VERSION=1.00 -s PSP_SYSTEM_VER=6.61 '$(if $(BENCHMARK_INPUTS),OneShot PSP Benchmark,$(if $(filter 1,$(SLOT_TEST)),OneShot: Single Slot Test,OneShot: World Machine Edition))' "$@"

$(UMD)/UMD_DATA.BIN: Makefile | $(UMD)
	printf '$(UMD_ID)|0000000000000000|0001|G' > "$@"

$(UMD)/SAVEDATA.SFO: runtime/make_savedata_sfo.py Makefile | $(UMD)
	"$(PYTHON)" "$<" "$@" $(if $(BENCHMARK_INPUTS),OSHTBENCH,$(DISC_ID))

CONTENT_INPUTS := $(shell find "$(GAME)/content" -print 2>/dev/null | sed 's/ /\\ /g')
GAMEDATA_INPUTS := $(shell find "$(GAME)/gamedata" -print 2>/dev/null | sed 's/ /\\ /g')

MAP_INPUTS := $(shell find "$(GAME)/gamedata/maps" -name '*.tmx' -print; find $(addprefix "$(GAME)"/,gamedata/autotiles gamedata/tilesets content/autotiles content/tilesets) -print | sed 's/ /\\ /g')
$(MAP_BACKGROUNDS): $(MAP_INPUTS) $(GAME)/gamedata/maps $(GAME)/gamedata/oneshot_tilesets.json runtime/bake_map_backgrounds.py runtime/prepare_textures.py Makefile | $(UMD)
	"$(PYTHON)" runtime/bake_map_backgrounds.py "$(GAME)" "$@"
	touch "$@"

ME_MUSIC_INPUTS := $(shell find $(GAME)/gamedata/music -name '*.ogg' -type f -print | sed 's/ /\\ /g')
$(ME_MUSIC): $(ME_MUSIC_INPUTS) $(GAME)/gamedata/music runtime/prepare_music.py Makefile
	"$(PYTHON)" runtime/prepare_music.py "$(GAME)/gamedata/music" "$@" --ffmpeg "$(FFMPEG)"
	touch "$@"

$(PSP_CONTENT): $(CONTENT_INPUTS) runtime/prepare_textures.py Makefile | $(UMD)
	"$(PYTHON)" runtime/prepare_textures.py "$(GAME)/content" "$@"
	touch "$@"

ifeq ($(CG_TILES),1)
$(CG_TILE_ASSET): $(PSP_CONTENT) $(CG_TILE_TOOL)
	"$(PYTHON)" $(CG_TILE_TOOL) --candidate-content "$(PSP_CONTENT)"
endif

$(UMD)/OneShot.iso: $(UMD)/PARAM.SFO $(UMD)/UMD_DATA.BIN $(UMD)/SAVEDATA.SFO $(BOOT)/boot.prx \
		$(BOOT)/ICON0.PNG $(BOOT)/PIC1.PNG $(BOOT)/prophecy-xmb.at3 tower-save.at3 \
		runtime/make_umd_iso.py $(PSP_CONTENT) $(MAP_BACKGROUNDS) $(CG_TILE_ASSET) $(ME_MUSIC) $(GAMEDATA_INPUTS) Makefile
	"$(PYTHON)" runtime/make_umd_iso.py "$@" --label ONESHOT \
		--umd-data "$(UMD)/UMD_DATA.BIN" \
		--add "UMD_DATA.BIN=$(UMD)/UMD_DATA.BIN" \
		--add "PSP_GAME/PARAM.SFO=$(UMD)/PARAM.SFO" \
		--add "PSP_GAME/ICON0.PNG=$(BOOT)/ICON0.PNG" \
		--add "PSP_GAME/PIC1.PNG=$(BOOT)/PIC1.PNG" \
		--add "PSP_GAME/SND0.AT3=$(BOOT)/prophecy-xmb.at3" \
		--add "PSP_GAME/SYSDIR/EBOOT.BIN=$(BOOT)/boot.prx" \
		--add "PSP_GAME/SYSDIR/BOOT.BIN=$(BOOT)/boot.prx" \
		--add "PSP_GAME/USRDIR/SAVEDATA.SFO=$(UMD)/SAVEDATA.SFO" \
		--add "PSP_GAME/USRDIR/TOWER.AT3=tower-save.at3" \
		--add "PSP_GAME/USRDIR/game/content=$(PSP_CONTENT)" \
		--add "PSP_GAME/USRDIR/game/mapbg=$(MAP_BACKGROUNDS)" \
		--add "PSP_GAME/USRDIR/game/gamedata=$(GAME)/gamedata" \
		--add "PSP_GAME/USRDIR/game/gamedata/music-me=$(ME_MUSIC)"

$(PSP_CSO): $(UMD)/OneShot.iso
	"$(MAXCSO)" --quiet --fast --format=cso1 --block=2048 "$<" -o "$@.tmp"
	mv -f -- "$@.tmp" "$@"

ifneq ($(abspath $(DIST_CSO)),$(abspath $(PSP_CSO)))
$(DIST_CSO): $(PSP_CSO)
	mkdir -p "$(@D)"
	cp -- "$<" "$@.tmp"
	mv -f -- "$@.tmp" "$@"
endif
