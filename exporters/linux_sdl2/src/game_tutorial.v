module main

import core
import core.gamescript

struct TutorialText {
	text string
mut:
	metrics  TutorialMetrics
	bindings []string
	keyboard bool
}

struct TutorialMetrics {
	fonts  GameFonts
	glyphs map[string][]GameTexture
}

fn (m TutorialMetrics) line_width(text string, small_font bool, glyphs bool) int {
	role := if small_font { FontRole.small } else { .game }
	if !glyphs { return m.fonts.measure(text, role, 1) }
	mut width := 0
	for run in input_glyph_runs(text) {
		if run.token {
			textures := m.glyphs[run.text] or { continue }
			for glyph in textures {
				width += glyph.w
			}
		} else {
			width += m.fonts.measure(run.text, role, 1)
		}
	}
	return width
}

fn (mut s GameSession) layout_tutorial(mut host WmeBootHost) ! {
	keyboard := s.logical.glyph_mode != .gamepad
	mut bindings := []string{}
	for action in input_glyph_actions {
		bindings << input_glyph_binding_paths(s.controls_mapping, action, keyboard).join('|')
	}
	if s.dialog.tutorial.bindings == bindings && s.dialog.tutorial.keyboard == keyboard {
		return
	}
	mut glyphs := map[string][]GameTexture{}
	for run in input_glyph_runs(s.dialog.tutorial.text) {
		if !run.token || run.text in glyphs { continue
		 }
		index := input_glyph_tokens.index(run.text)
		mut textures := []GameTexture{}
		for path in bindings[index].split('|') {
			tex := host.assets.load(path)!
			if tex.w <= 0 || tex.h < tex.w { return error('invalid tutorial glyph atlas: ${path}') }
			textures << tex
		}
		glyphs[run.text] = textures
	}
	metrics := TutorialMetrics{
		fonts:  host.assets.fonts
		glyphs: glyphs
	}
	s.dialog.special.feed(s.dialog.tutorial.text, s.saves.player_name, s.world.variables, metrics)
	s.dialog.tutorial.metrics = metrics
	s.dialog.tutorial.bindings = bindings
	s.dialog.tutorial.keyboard = keyboard
}

fn (e Exporter) draw_game_tutorial(s GameSession, mut assets GameAssets) ! {
	box := s.dialog.special
	bg := assets.load('pictures/instruction_bg')!
	draw_game_texture(e.renderer, bg, SdlRect{0, 0, bg.w, bg.h}, SdlRect{0, 0, 640, 480},
		u8(255 * box.alpha), C.SDL_BLENDMODE_BLEND, 255)
	alpha := u8(255 * box.alpha * box.alpha)
	white := core.Color{255, 255, 255, alpha}
	dark := core.Color{134, 65, 7, alpha}
	orange := core.Color{251, 130, 0, alpha}
	offsets := [gamescript.Vec2{1, 0}, gamescript.Vec2{-1, 0},
		gamescript.Vec2{0, 1}, gamescript.Vec2{0, -1}]
	for i, line in box.lines {
		pos :=
			box.tutorial_line_position(i, s.locale.current.lang_code, s.dialog.tutorial.keyboard)!.scale(2)
		if i == 0 {
			for delta in offsets {
				assets.fonts.draw(e.renderer, line, pos.x + 4 * delta.x, pos.y + 4 * delta.y, FontPaint{
					scale: 2
					color: orange
				})
			}
			for delta in offsets {
				assets.fonts.draw(e.renderer, line, pos.x + 2 * delta.x, pos.y + 2 * delta.y, FontPaint{
					scale: 2
					color: white
				})
			}
			assets.fonts.draw(e.renderer, line, pos.x, pos.y, FontPaint{ scale: 2, color: dark })
			continue
		}
		mut x := pos.x
		for run in input_glyph_runs(line) {
			if run.token {
				textures := s.dialog.tutorial.metrics.glyphs[run.text] or { continue }
				for glyph in textures {
					draw_game_texture(e.renderer, glyph, input_glyph_source(glyph, s.world.frame_count), SdlRect{x, pos.y - 16, glyph.w * 2, glyph.w * 2},
						alpha, C.SDL_BLENDMODE_BLEND, 255)
					x += glyph.w * 2
				}
			} else {
				for delta in offsets {
					assets.fonts.draw(e.renderer, run.text, x + 2 * delta.x, pos.y + 2 * delta.y, FontPaint{
						role:  .small
						scale: 2
						color: dark
					})
				}
				assets.fonts.draw(e.renderer, run.text, x, pos.y, FontPaint{
					role:  .small
					scale: 2
					color: white
				})
				x += assets.fonts.measure(run.text, .small, 2)
			}
		}
	}
}
