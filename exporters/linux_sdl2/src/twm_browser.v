module main

import core.gamescript

fn new_browser_slider() gamescript.SliderControl {
	mut slider := gamescript.new_slider_control('', 0, 1, gamescript.Vec2{343, 23}, 176, true, true)
	slider.active = false
	slider.scroll_zone = gamescript.Rect{0, 22, 360, 178}
	return slider
}

fn twm_window_title(title string, locale gamescript.LanguageManager) string {
	if title.starts_with('/') {
		return title.split('/').map(locale.twm_text(it)).join('/')
	}
	return locale.twm_text(title)
}

struct TwmBreadcrumb {
	area gamescript.Rect
	path string
	name string
}

fn twm_breadcrumbs(path string, p gamescript.Vec2, locale gamescript.LanguageManager, fonts GameFonts) []TwmBreadcrumb {
	mut out := []TwmBreadcrumb{}
	slash_width := fonts.measure_twm_line('/', .os, 2)
	mut x := p.x + 24 + slash_width + 2
	mut current := '/'
	for part in path.split('/').filter(it != '') {
		current += part + '/'
		name := locale.twm_text(part)
		width := fonts.measure_twm_line(name, .os, 2) + 4
		if x + width > p.x + 338 { break
		 }
		out << TwmBreadcrumb{
			area: gamescript.Rect{x, p.y + 2, width, 16}
			path: current
			name: name
		}
		x += width + slash_width + 2
	}
	return out
}

fn (e Exporter) draw_twm_breadcrumbs(mut assets GameAssets, view TwmWindowView, p gamescript.Vec2, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	slash_width := assets.fonts.measure_twm_line('/', .os, 2)
	for i, crumb in twm_breadcrumbs(view.browser.path, p, locale, assets.fonts) {
		area := crumb.area
		hover := i == view.browser_hover
		paint := FontPaint{
			...twm_font
			color: twm_color(theme.primary, 255)
		}
		assets.fonts.draw(e.renderer, '/', area.x - slash_width - 1, area.y + 2, paint)
		e.fill_twm_rect(area, twm_color(theme.primary, 255))
		if !hover { e.fill_twm_rect(area.shrink(1), twm_color(theme.background, 255)) }
		text_color := if hover { theme.background } else { theme.primary }
		assets.fonts.draw_centered(e.renderer, crumb.name, area.x + area.w / 2, area.y + 2, FontPaint{ ...twm_font, color: twm_color(text_color,
			255) })
	}
}
