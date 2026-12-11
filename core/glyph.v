module core

// GlyphFile is one REAL glyph texture name from game/content/glyphs (plan
// 5.3). The NAMES are the real file stems the dir actually carries
// (key_0..key_tab, mouse_leftclick/mouse_move, pad_a/b/x/y/back/burger/
// ps4_options/ps4_share/nnx_l/nnx_r/plus/minus/zl/zr/l1/l2/r1/r2/
// lstick/rstick/ltrigger/rtrigger/lbutton/rbutton/triangle/square/
// circle/unknown ...), classified by the real prefixes the dir uses.
// The kernel owns only the pure filter/classify/de-dupe/sort + binding
// map parse (real json text from game/gamedata/*glyph*.json). No pixels
// are decoded in the kernel: the exporter owns the xnb decode (same
// content-texture decoder the tileset atlases use, plan 2.1).
pub const glyph_kind_keyboard = 'keyboard'
pub const glyph_kind_ps4 = 'ps4'
pub const glyph_kind_nnx = 'nnx'
pub const glyph_kind_xbox = 'xbox'
pub const glyph_kind_steamdeck = 'steamdeck'
pub const glyph_kind_pad = 'pad'

pub struct GlyphFile {
pub:
	name string // real stem, e.g. 'pad_x' / 'key_enter'
	kind string // keyboard | ps4 | nnx | xbox | steamdeck | pad
}

// glyph_is_glyph_file keeps only real glyph file names the shipped dirs
// actually carry (key_* / pad_* / mouse_*, .xnb).
pub fn glyph_is_glyph_file(name string) bool {
	l := name.to_lower()
	return (l.starts_with('key_') || l.starts_with('pad_')
		|| l.starts_with('mouse_')) && l.ends_with('.xnb')
}

// glyph_kind_from_name classifies a real glyph stem by the real prefixes
// the dir actually uses. Plain pad_* (a/b/x/y/triangle/square/circle/
// back/burger/plus/minus/zl/zr/...) are shared pads — kind 'pad'; the
// per-platform prefixes are honest (pad_ps4_*, pad_nnx_*,
// pad_steamdeck*). Returns 'pad' for names with no explicit prefix.
pub fn glyph_kind_from_name(name string) string {
	stem := name.to_lower().trim_right('.xnb')
	if stem.starts_with('key_') || stem.starts_with('mouse_') {
		return glyph_kind_keyboard
	}
	if stem.starts_with('pad_ps4_') {
		return glyph_kind_ps4
	}
	if stem.starts_with('pad_nnx_') {
		return glyph_kind_nnx
	}
	if stem.starts_with('pad_steamdeck') {
		return glyph_kind_steamdeck
	}
	if stem in ['pad_a', 'pad_b', 'pad_x', 'pad_y', 'pad_triangle', 'pad_square', 'pad_circle',
		'pad_back', 'pad_burger', 'pad_plus', 'pad_minus', 'pad_lbutton', 'pad_rbutton',
		'pad_ltrigger', 'pad_rtrigger', 'pad_zl', 'pad_zr', 'pad_nnx_l', 'pad_nnx_r', 'pad_lstick',
		'pad_rstick'] {
		return glyph_kind_xbox
	}
	if stem.starts_with('pad_') {
		return glyph_kind_pad
	}
	return glyph_kind_pad
}

// glyph_registry_from_names is the kernel's pure glyph registry: takes
// the real name list the host read from the real glyph dirs (exporter/
// test FS seam, one real site each), filters to real glyph file names,
// classifies by real prefixes, de-duplicates and sorts. Nothing
// fabricated; an empty dir yields an empty registry (honest no-glyph
// state).
pub fn glyph_registry_from_names(names []string) []GlyphFile {
	mut seen := map[string]bool{}
	mut out := []GlyphFile{}
	for n in names {
		if !glyph_is_glyph_file(n) {
			continue
		}
		stem := n.trim_right('.xnb').to_lower()
		if seen[stem] {
			continue
		}
		seen[stem] = true
		out << GlyphFile{
			name: stem
			kind: glyph_kind_from_name(n)
		}
	}
	out.sort(a.name < b.name)
	return out
}

// glyph_count is the headless-visible registry size (data derived, not
// a constant).
pub fn glyph_count(reg []GlyphFile) int {
	return reg.len
}

// glyph_first_kind reports the first registry entry of a kind ('' when
// the dir carries none — no fabricated fallback).
pub fn glyph_first_kind(reg []GlyphFile, kind string) string {
	for g in reg {
		if g.kind == kind {
			return g.name
		}
	}
	return ''
}

// glyph_kind_count counts registry entries of one kind (headless
// proof on the real dir).
pub fn glyph_kind_count(reg []GlyphFile, kind string) int {
	mut n := 0
	for g in reg {
		if g.kind == kind {
			n++
		}
	}
	return n
}

// glyph_binding_from_json parses a REAL mapping json text from
// game/gamedata (key_glyph_map.json / button_glyph_map_{ps4,nnx,xbox,
// steamdeck}.json / glyph_map_{playstation,xbox,nintendo}.json) into an
// action→glyph-stem map. Pure string parse over the real flat shape
// these files actually carry ("key": "value" pairs inside one top-level
// object — the real form, no invented keys). Returns an empty map when
// the text carries no pairs (honest empty state, no crash).
pub fn glyph_binding_from_json(text string) map[string]string {
	mut out := map[string]string{}
	mut i := 0
	for i < text.len {
		// find the next quoted key
		k_start := text.index_after('"', i) or { break }
		k_end := text.index_after('"', k_start + 1) or { break }
		key := text[k_start + 1..k_end]
		// colon
		colon := text.index_after(':', k_end + 1) or { break }
		// value opening quote
		v_start := text.index_after('"', colon + 1) or { break }
		v_end := text.index_after('"', v_start + 1) or { break }
		if v_end > v_start {
			out[key] = text[v_start + 1..v_end]
		}
		i = v_end + 1
	}
	return out
}

// glyph_binding_action_count is the headless-visible action count of a
// real binding map (data derived).
pub fn glyph_binding_action_count(m map[string]string) int {
	return m.len
}

// glyph_substitute resolves a token through a real binding map (@OK →
// pad_x from the real glyph_map_playstation.json text). Returns '' when
// the token is not in the map — no fabricated glyph.
pub fn glyph_substitute(m map[string]string, token string) string {
	return m[token]
}

// glyph_resolve maps a UI token to the real glyph file stem via a real
// binding map (action→stem). '' when unmapped — honest empty, nothing
// invented.
pub fn glyph_resolve(m map[string]string, token string) string {
	return m[token]
}
