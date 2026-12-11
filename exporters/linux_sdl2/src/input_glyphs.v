module main

import core.gamescript
import math

// Keep @MOVEMOUSE before @MOVE, as in InputManager.GlyphPattern.
const input_glyph_tokens = ['@MOVEMOUSE', '@CLICK', '@MAINMENU', '@INVENTORY', '@MASHTEXT', '@CANCEL',
	'@MOVE', '@RUN', '@UP', '@DOWN', '@LEFT', '@RIGHT', '@OK', '@FULLSCREEN']
const input_glyph_actions = ['move_mouse', 'mouse_button', 'main_menu', 'inventory', 'mash_text',
	'cancel', 'move', 'run', 'up', 'down', 'left', 'right', 'ok', 'fullscreen']

struct InputGlyphRun {
	text  string
	token bool
}

fn input_glyph_runs(line string) []InputGlyphRun {
	mut runs := []InputGlyphRun{}
	mut i, mut start := 0, 0
	for i < line.len {
		mut matched := false
		if line[i] == `@` {
			for token in input_glyph_tokens {
				if !line[i..].starts_with(token) {
					continue
				}
				if i > start {
					runs << InputGlyphRun{
						text: line[start..i]
					}
				}
				runs << InputGlyphRun{
					text:  token
					token: true
				}
				i += token.len
				start = i
				matched = true
				break
			}
		}
		if !matched {
			i++
		}
	}
	if start < line.len {
		runs << InputGlyphRun{
			text: line[start..]
		}
	}
	return runs
}

fn input_key_glyph_path(key string) string {
	glyph := gamescript.control_key_glyph(key)
	return 'glyphs/keys/' + if glyph == '' {
		'key_unknown'
	} else {
		glyph
	}
}

fn input_glyph_binding_paths(mapping gamescript.InputMapping, action string, keyboard bool) []string {
	if !keyboard {
		return ['glyphs/' + gamescript.control_pad_glyph(mapping.gamepad[action])]
	}
	return match action {
		'move_mouse' { ['glyphs/keys/mouse_move'] }
		'mouse_button' { ['glyphs/keys/mouse_leftclick'] }
		'move' { ['up', 'down', 'left', 'right'].map(input_key_glyph_path(mapping.keyboard[it])) }
		else { [input_key_glyph_path(mapping.keyboard[action])] }
	}
}

fn input_glyph_source(tex GameTexture, frame_count i64) SdlRect {
	frame := int(frame_count / 20 % math.max(1, tex.h / tex.w))
	return SdlRect{0, frame * tex.w, tex.w, tex.w}
}
