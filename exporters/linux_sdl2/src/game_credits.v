module main

import core
import core.gamescript

// CreditsBox.cs uses a 640x480 target. Its layout is expressed in logical
// coordinates for normal credits and in target pixels for small credits.
fn (e Exporter) draw_game_credits(box gamescript.SpecialBox, inverted bool, fonts GameFonts) {
	alpha := u8(box.alpha * 255)
	bg := if inverted { u8(0) } else { u8(255) }
	fg := u8(255) - bg
	e.fill_game_screen(core.Color{bg, bg, bg, alpha})
	for line in box.credit_draw_lines() {
		role := if line.header { FontRole.small } else { .game }
		paint := FontPaint{role: role, scale: line.scale, color: core.Color{fg, fg, fg, alpha}}
		fonts.draw(e.renderer, line.left, 40, line.y, paint)
		fonts.draw_centered(e.renderer, line.center, 320, line.y, paint)
		fonts.draw(e.renderer, line.right, 600 - fonts.measure(line.right, role, line.scale), line.y, paint)
	}
}

// Keep the additional walk-through credits in the same coordinate system
// and tint as CreditsTextEntity, without adding mutable map entities.
fn (e Exporter) draw_port_walk_credits(s GameSession, fonts GameFonts) {
	tint := gamescript.credits_entity_tint
	for i, line in gamescript.port_credit_lines(s.locale.current.lang_code) {
		if pos := gamescript.port_walk_credit_position(s.world.tilemap.map_id, i, line.header, s.world.tilemap.camera) {
			role := if line.header { FontRole.small } else { .game }
			fonts.draw_centered(e.renderer, line.center, pos.x, pos.y, FontPaint{
				role: role
				color: core.Color{tint.r, tint.g, tint.b, tint.a}
			})
		}
	}
}
