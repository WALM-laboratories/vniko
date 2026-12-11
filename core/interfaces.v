module core

import x.json2

// Renderer is the platform-agnostic drawing surface.
// Exporters implement it: SDL2 on Linux, GS/PSGL/D3D9 on consoles.
// The core kernel owns scene/what-to-draw; the exporter owns how.
pub interface Renderer {
mut:
	init(width int, height int) !
	clear(c Color)
	draw_tile(tileset_id int, tile_id int, dst Rect)
	present()
	shutdown()
}

// Audio is the platform-agnostic sound seam. Stub for Phase 2; real
// backends (OpenAL/SPU2/XAudio2) fill it later.
pub interface Audio {
mut:
	play_sound(id int)
	stop_music()
	set_volume(v f32)
}

// MusicOutput starts a catalog track and returns the decoded PCM byte count.
pub interface MusicOutput {
mut:
	play_music(track AudioTrack) !int
}

// InputEvent is one key change coming from the exporter.
pub enum InputKey {
	up
	down
	left
	right
	confirm
	cancel
	menu
}

pub struct InputEvent {
pub:
	key     InputKey
	pressed bool
}

// Input is the platform-agnostic input seam.
pub interface Input {
mut:
	poll() []InputEvent
	key_down(k InputKey) bool
}

// Fs is the platform-agnostic file seam. Core data lives under
// game/gamedata; exporters map it to host FS / disc IO.
pub interface Fs {
	read(path string) !string
	exists(path string) bool
}

// Random is the platform-agnostic RNG seam (seeded by exporter).
pub interface Random {
	int_range(min int, max int) int
}

// --- plan 5.5: save/flag + item registry (kernel, platform-agnostic) ---
// The REAL shapes live in game/gamedata/oneshot_flag_names.json
// ({"flags":[{"id":int,"name":str},...]}) and oneshot_items.json
// ({"items":[{"id":int,"name":str,"icon_name":str,"description":str,
//   "common_event_id":int},...]}). The kernel owns only the pure parse of
// the text the exporter read through the Fs seam — no FS, no render.

pub struct SaveFlag {
pub:
	id   int    // real id (0..475 in the shipped file; first/last carry '')
	name string // real name ('' for unlabelled ids — honest empty, not fake)
}

pub struct SaveItem {
pub:
	id          int
	name        string
	icon        string @[json: 'icon_name']
	description string
	event_id    int @[json: 'common_event_id']
}

struct SaveFlagFile {
	flags []SaveFlag
}

struct SaveItemFile {
	items []SaveItem
}

// saveflags_entries_from_json parses the REAL oneshot_flag_names.json text
// into the kernel's pure SaveFlag list. The shipped file carries trailing
// commas outside strings — jsonutil strips them the same way minimap (5.4)
// nodes do. Absent/empty text yields an empty list (honest no-flag state).
pub fn saveflags_entries_from_json(text string) []SaveFlag {
	mut clean := jsonutil_strip_trailing_commas(text)
	if clean.trim_space() == '' {
		return []
	}
	ff := json2.decode[SaveFlagFile](clean) or { return [] }
	return ff.flags
}

// item_entries_from_json parses the REAL oneshot_items.json text into the
// kernel's pure SaveItem list (same jsonutil seam as flags/nodes).
pub fn item_entries_from_json(text string) []SaveItem {
	mut clean := jsonutil_strip_trailing_commas(text)
	if clean.trim_space() == '' {
		return []
	}
	fi := json2.decode[SaveItemFile](clean) or { return [] }
	return fi.items
}

// Headless-visible sizes (data derived; first name '' when none).
pub fn saveflags_count(flags []SaveFlag) int {
	return flags.len
}

pub fn saveflags_nonempty_count(flags []SaveFlag) int {
	return flags.filter(it.name != '').len
}

pub fn saveflags_first_name(flags []SaveFlag) string {
	for f in flags {
		if f.name != '' {
			return f.name
		}
	}
	return ''
}

pub fn item_count(items []SaveItem) int {
	return items.len
}

pub fn item_icon_count(items []SaveItem) int {
	return items.filter(it.icon != '').len
}

pub fn item_desc_count(items []SaveItem) int {
	return items.filter(it.description != '').len
}

pub fn item_first_name(items []SaveItem) string {
	if items.len > 0 {
		return items[0].name
	}
	return ''
}
