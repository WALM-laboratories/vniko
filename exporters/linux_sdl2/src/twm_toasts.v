module main

import core.gamescript

fn (mut s GameSession) queue_twm_unlock_toast(notice gamescript.UnlockNotice, locale gamescript.LanguageManager) {
	if !notice.toast { return }
	mut title := notice.id
	mut icon := ''
	match notice.kind {
		.achievement {
			icon = 'achievements/' + notice.id.to_lower()
			for entry in s.achievement_catalog {
				if entry.id == notice.id {
					title = locale.get('achievement', '${entry.id}:title', entry.title)
					break
				}
			}
		}
		.profile {
			icon = 'profile_toasts/' + notice.id
			title = locale.get('contact', '${notice.id}:title', title)
		}
		.wallpaper {
			if w := s.desktop.wallpapers[notice.id] {
				title = locale.get('wallpaper', notice.id, w.display_name)
			}
		}
		.theme {
			if t := s.themes[notice.id] { title = locale.get('theme', notice.id, t.display_name) }
		}
		else {
			return
		}
	}

	s.twm_toasts.add(icon, locale.twm_text('unlock_${notice.kind}_toast').replace('{0}', title))
}

fn (e Exporter) draw_twm_toasts(mut assets GameAssets, manager gamescript.ToastManager, theme gamescript.TwmTheme, canvas gamescript.Vec2) ! {
	for toast in manager.draw_states(canvas) {
		area := toast.bounds
		e.fill_twm_rect(area, twm_color(theme.primary, toast.alpha))
		e.fill_twm_rect(area.shrink(2), twm_color(theme.background, toast.alpha))
		mut x := area.x + 8
		if toast.icon != '' {
			if tex := assets.load(toast.icon) {
				draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{area.x + 4,
					area.y + (area.h - tex.h) / 2, tex.w, tex.h}, toast.alpha,
					C.SDL_BLENDMODE_BLEND, 255)
				x = area.x + 8 + tex.w
			}
		}
		for i, line in toast.lines {
			text := assets.fonts.fit_twm(line, .os, 2, area.x + area.w - x - 4)
			assets.fonts.draw(e.renderer, text, x,
				area.y + (44 - toast.lines.len * 12) / 2 + i * 12, FontPaint{ ...twm_font, color: twm_color(theme.primary,
				toast.alpha) })
		}
	}
}
