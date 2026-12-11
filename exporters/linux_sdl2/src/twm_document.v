module main

import core.gamescript
import os

// Document wrapping uses GameSmall, not the main dialogue font.
struct DocumentMetrics {
	fonts GameFonts
}

fn (m DocumentMetrics) glyph_width(character rune) int {
	font, glyph := m.fonts.resolve(.small, character)
	return font.advance(glyph, character)
}

fn read_twm_document(wd string, language string, file string) !string {
	if file == '' || file != os.file_name(file) || file in ['.', '..'] {
		return error('invalid virtual document name')
	}
	path := os.join_path(wd, 'game/gamedata/loc', language, 'txt', file + '.txt')
	if os.is_file(path) { return os.read_file(path) }
	return os.read_file(os.join_path(wd, 'game/gamedata/txt', file + '.txt'))
}

fn (mut s GameSession) open_twm_document(title string, name string, code string, mut host WmeBootHost) ! {
	file := gamescript.document_resource_id(name)
	text := read_twm_document(host.wd, host.locale.current.lang_code, file)!
	alphabet := read_twm_document(host.wd, host.locale.current.lang_code, 'random_letters')!.runes()
	doc := gamescript.new_document_window(title, name, text, code, DocumentMetrics{
		fonts: host.assets.fonts
	}, alphabet, mut s.rng)
	id := s.windows.add_window(.document, name, doc.window)!
	if id !in s.desktop_views {
		s.desktop_views[id] = TwmWindowView{
			document:          doc
			document_alphabet: alphabet
		}
		s.taskbar.add_window(id)
	}
}

fn (mut s GameSession) tick_twm_documents() {
	for id, mut view in s.desktop_views {
		if mut doc := view.document {
			doc.tick(view.document_alphabet, mut s.rng)
			view.document = doc
			s.desktop_views[id] = view
		}
	}
}

struct DocumentGlyph {
	texture GameTexture
	pos     gamescript.Vec2
}

fn (e Exporter) draw_twm_document(mut assets GameAssets, doc gamescript.DocumentWindow, p gamescript.Vec2, locale gamescript.LanguageManager, theme gamescript.TwmTheme, mapping gamescript.InputMapping, keyboard bool, frame_count i64) ! {
	paint := FontPaint{role: .small, color: twm_color(theme.primary_variant, 255)}
	mut glyphs := []DocumentGlyph{}
	for row, line in doc.visible_lines() {
		mut x := p.x + 4
		y := p.y + 8 + row * 18
		if line.letters.any(it.glitched) {
			for letter in line.letters {
				color := if letter.glitched { theme.primary } else { theme.primary_variant }
				assets.fonts.draw(e.renderer, letter.display, x, y, FontPaint{
					...paint
					color: twm_color(color, 255)
				})
				x += letter.width
			}
			continue
		}
		mut glyph_x := x
		for run in input_glyph_runs(line.text()) {
			if !run.token {
				assets.fonts.draw(e.renderer, run.text, x, y, paint)
				width := assets.fonts.measure(run.text, .small, 1)
				x += width
				glyph_x += width
				continue
			}
			action := input_glyph_actions[input_glyph_tokens.index(run.text)]
			for path in input_glyph_binding_paths(mapping, action, keyboard) {
				tex := assets.load_plain(path)!
				glyphs << DocumentGlyph{tex, gamescript.Vec2{glyph_x, y - 8}}
				// The reference advances the text-only pass at scale 1 and
				// draws the glyph overlay in desktop coordinates at scale 2.
				x += tex.w * 2
				glyph_x += tex.w
			}
		}
	}
	color := gamma_color(paint.color, assets.gamma)
	for glyph in glyphs {
		tex := glyph.texture
		dst := SdlRect{glyph.pos.x, glyph.pos.y, tex.w, tex.w}
		draw_twm_icon_slice(e.renderer, tex, input_glyph_source(tex, frame_count), dst, color)
	}
	e.draw_twm_slider(mut assets, doc.slider, p, locale, theme)!
}
