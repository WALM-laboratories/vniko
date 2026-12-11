module main

import os

// PSP texture resolution. The PSP memory stick is a case-insensitive FAT
// volume, so probing the concrete path is both correct and much cheaper
// than indexing every .xnb under game/content. PPSSPP's virtual directory
// listing also drops entries for large host directories, so the desktop
// build's walk-based index cannot be relied on here.
struct TextureResolver {
mut:
	root  string
	ready bool
}

fn (mut r TextureResolver) initialize(root string) ! {
	if r.ready {
		return
	}
	if !os.is_dir(root) {
		return error('texture content root not found: ${root}')
	}
	r.root = root
	r.ready = true
}

// The game stores glyph names using the host's SDL controller layout, which
// is the Xbox layout on desktop. On the PSP the same physical positions are
// the PlayStation buttons, so map the asset names to the PlayStation set.
// This covers every consumer of control_pad_glyph without forking each UI
// source file.
fn psp_glyph_alias(key string) string {
	return match key {
		'glyphs/pad_a' { 'glyphs/pad_x' } // A -> Cross
		'glyphs/pad_b' { 'glyphs/pad_circle' }
		'glyphs/pad_x' { 'glyphs/pad_square' }
		'glyphs/pad_y' { 'glyphs/pad_triangle' }
		'glyphs/pad_ltrigger' { 'glyphs/pad_l1' }
		'glyphs/pad_rtrigger' { 'glyphs/pad_r1' }
		'glyphs/pad_lbutton' { 'glyphs/pad_l1' }
		'glyphs/pad_rbutton' { 'glyphs/pad_r1' }
		'glyphs/pad_burger' { 'glyphs/pad_ps4_options' }
		'glyphs/pad_back' { 'glyphs/pad_ps4_share' }
		// The PSP has a single analog nub; both stick hints use its glyph.
		'glyphs/pad_rstick' { 'glyphs/pad_lstick' }
		else { key }
	}
}

fn (r TextureResolver) resolve_candidate(candidate string) !string {
	path := os.join_path(r.root, candidate)
	if os.is_file(path) {
		return path
	}
	return ''
}

fn (r TextureResolver) resolve(name string, language string) !string {
	key := psp_glyph_alias(name.replace('\\', '/'))
	parts := key.split('/')
	if key == '' || parts.any(it == '' || it == '.' || it == '..') || key.contains(':') {
		return error('invalid texture resource key: ${name}')
	}
	if language != '' {
		localized := if parts.len > 1 {
			parts[..parts.len - 1].join('/') + '/' + language + '/' + parts.last()
		} else {
			language + key
		}
		path := r.resolve_candidate(localized + '.xnb')!
		if path != '' {
			return path
		}
	}
	path := r.resolve_candidate(key + '.xnb')!
	if path != '' {
		return path
	}
	// A few NPC sheets ship with uppercase names, while actor keys are
	// normalized to lowercase. HostFS does not emulate FAT case folding.
	if parts.len == 2 && parts[0] == 'npc' {
		alternate := r.resolve_candidate('npc/' + parts[1].to_upper() + '.xnb')!
		if alternate != '' {
			return alternate
		}
	}
	return error('texture not found: key=${name}, locale=${language}, root=${r.root}, stage=resolve')
}
