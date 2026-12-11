#!/usr/bin/env bash
# Functional PPSSPP smoke run in an isolated config/home.
#
# This proves that the CSO boots and reaches the game loop; it says nothing
# about physical-PSP frame pacing. Capture timings only from hardware CSVs.
set -u

here=$(cd "$(dirname "$0")/.." && pwd)
iso=${1:-"$here/dist/ISO/OneShot-PSP.cso"}
ppsspp=${PPSSPP:-ppsspp}
seconds=${TIMEOUT:-60}

if [ ! -f "$iso" ]; then
    echo "smoke: missing image: $iso" >&2
    exit 1
fi
if ! command -v "$ppsspp" >/dev/null 2>&1; then
    echo "smoke: PPSSPP executable not found: $ppsspp" >&2
    exit 1
fi

sandbox=$(mktemp -d "${TMPDIR:-/tmp}/oneshot-ppsspp.XXXXXX")
cleanup() { rm -rf -- "$sandbox"; }
trap cleanup EXIT INT TERM

export HOME="$sandbox/home"
export XDG_CONFIG_HOME="$sandbox/config"
export XDG_DATA_HOME="$sandbox/data"
export XDG_CACHE_HOME="$sandbox/cache"
mkdir -p "$HOME" "$XDG_CONFIG_HOME/ppsspp/PSP/SYSTEM" \
    "$XDG_DATA_HOME/ppsspp/PSP/SAVEDATA" "$XDG_CACHE_HOME"

cat > "$XDG_CONFIG_HOME/ppsspp/PSP/SYSTEM/ppsspp.ini" <<'INI'
[General]
FirstRun = False
RunCount = 1
[Graphics]
Backend = 0
InternalResolution = 1
FrameSkip = 0
AutoFrameSkip = False
HardwareTransform = True
[SystemParam]
PSPModel = 1
CPUSpeed = 333
[Sound]
Enable = True
INI

log="$sandbox/ppsspp.log"
timeout "$seconds" "$ppsspp" --graphics=gles --escape-exit --log="$log" "$iso" \
    >"$sandbox/stdout.log" 2>&1
status=$?
# 124 means the watchdog stopped a running emulator, which is the normal path.
if [ "$status" -ne 0 ] && [ "$status" -ne 124 ]; then
    echo "smoke: PPSSPP exited with status $status" >&2
    tail -40 "$sandbox/stdout.log" >&2
    [ -f "$log" ] && tail -40 "$log" >&2
    exit "$status"
fi

guest_dirs=("$XDG_CONFIG_HOME/ppsspp/PSP" "$XDG_DATA_HOME/ppsspp/PSP")
boot_log=$(find "${guest_dirs[@]}" -type f -name boot.log -print -quit 2>/dev/null || true)
markers='boot: enter game main|game: first_frame|walm: played'
if [ -z "$boot_log" ] || ! grep -qE "$markers" "$boot_log"; then
    echo "smoke: no boot/first-frame markers in guest log" >&2
    [ -n "$boot_log" ] && tail -40 "$boot_log" >&2
    tail -40 "$log" >&2
    exit 1
fi

echo "smoke: PPSSPP reached the game loop (functional check only)"
grep -E 'boot:|game:|walm:|perf:' "$boot_log" | tail -20
csv=$(find "${guest_dirs[@]}" -type f -name 'perf-*.csv' -print -quit 2>/dev/null || true)
if [ -n "$csv" ]; then
    echo "smoke: profiler CSV: $csv"
fi
