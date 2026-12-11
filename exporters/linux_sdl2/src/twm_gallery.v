module main

import core.gamescript
import math

fn C.SDL_GetTextureScaleMode(texture voidptr, mode &int) int

fn (mut s GameSession) open_gallery(mut host WmeBootHost) ! {
	if s.windows.is_open(.gallery) {
		s.windows.add_window(.gallery, '', gamescript.TWMWindow{})!
		return
	}
	catalog := read_game_data[gamescript.GalleryInfoMetadata](host.wd,
		gamescript.gallery_info_metadata_path)!
	glitched := s.desktop.in_solstice && s.unlocks.cgs.len > 0 && s.rng.next_int(16) == 15
	mut gallery := gamescript.new_gallery_window(catalog.cg_list, s.unlocks.cgs, glitched)
	configure_gallery(mut gallery, s.windows.screen, mut host)!
	id := s.windows.add_window(.gallery, '', gallery.window)!
	gallery.window = s.windows.windows[s.windows.index(id)].window
	s.desktop_views[id] = TwmWindowView{
		gallery:         gallery
		gallery_catalog: catalog.cg_list
	}
	s.taskbar.add_window(id)
}

fn gallery_caption(gallery gamescript.GalleryWindow, locale gamescript.LanguageManager) string {
	if gallery.glitched { return '???' }
	cg := gallery.current() or { return '' }
	return locale.get('cg', cg.image_id, cg.display_name)
}

fn configure_gallery(mut gallery gamescript.GalleryWindow, screen gamescript.Vec2, mut host WmeBootHost) ! {
	mut dimensions := gamescript.Vec2{320, 240}
	if cg := gallery.current() {
		tex := host.assets.load('pictures/' + cg.image_id)!
		dimensions = gamescript.Vec2{tex.w, tex.h}
	}
	gallery.configure(dimensions, screen)!
	if gallery.current() != none {
		gallery.window.title = host.locale.twm_text('gallery_app') + ' - ' +
			gallery_caption(gallery, host.locale)
	}
}

fn (s GameSession) maximized_gallery_id() ?int {
	for w in s.windows.windows {
		if w.program == .gallery && w.window.maximized && !w.window.minimized {
			return w.id
		}
	}
	return none
}

fn (mut s GameSession) toggle_gallery(id int) ! {
	mut view := s.desktop_views[id] or { return error('gallery view is missing') }
	index := s.windows.index(id)
	if index < 0 { return error('gallery window is missing') }
	if mut gallery := view.gallery {
		gallery.window = s.windows.windows[index].window
		title := gallery.window.title
		gallery.toggle_fullscreen(gallery.image_size, s.windows.screen)!
		gallery.window.title = title
		s.windows.windows[index].window = gallery.window
		view.gallery = gallery
		s.desktop_views[id] = view
		s.windows.bring_to_front(id)
	}
}

fn (mut s GameSession) sync_gallery_unlocks(mut host WmeBootHost) ! {
	mut changed := false
	for name in s.pictures.take_cg_requests() {
		if s.unlocks.unlock(.cg, name) { changed = true }
	}
	if !changed { return }
	for notice in s.unlocks.take_notices() {
		gamescript.apply_unlock_filesystem(notice, mut s.world.filesystem)!
		s.queue_twm_unlock_toast(notice, host.locale)
		if notice.kind != .cg { continue
		 }
		for i, w in s.windows.windows {
			if w.program != .gallery { continue
			 }
			mut view := s.desktop_views[w.id] or { continue }
			if mut gallery := view.gallery {
				was_empty := gallery.images.len == 0
				gallery.add_image(view.gallery_catalog, notice.id)
				if was_empty && gallery.images.len > 0 {
					gallery.window = w.window
					configure_gallery(mut gallery, s.windows.screen, mut host)!
					s.windows.windows[i].window = gallery.window
				}
				view.gallery = gallery
				s.desktop_views[w.id] = view
			}
		}
	}
	s.desktop_changed = true
}

fn (e Exporter) draw_gallery(mut assets GameAssets, gallery gamescript.GalleryWindow, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	w := gallery.window
	p := if w.maximized { gamescript.Vec2{} } else { w.content_origin() }
	if w.maximized {
		e.fill_twm_rect(gamescript.Rect{0, 0, w.content_size.x, w.content_size.y}, twm_color(theme.background,
			255))
	}
	if cg := gallery.current() {
		base := if gallery.glitched { 'pictures/ohno' } else { 'pictures/' + cg.image_id }
		if cg.oversize && !w.maximized {
			tex := assets.load(base)!
			e.draw_gallery_layer(tex, gamescript.Rect{0, 0, tex.w, tex.h}, p, f32(240) / tex.h,
				true)
		} else {
			mut offset := p
			mut scale := f32(cg.scale) / 2
			mut linear := false
			mut size := (if cg.has_custom_window_size() {
				cg.override_window_size
			} else {
				gamescript.Vec2{320, 240}
			}).scale(2 / cg.scale)
			if w.maximized {
				metrics := gamescript.gallery_fullscreen_metrics(cg, gallery.image_size,
					w.content_size)!
				size = metrics.source_size
				draw_space := gamescript.Vec2{w.content_size.x - if cg.fit_horizontal {
					16
				} else {
					0
				}, w.content_size.y - 40}.scale(2)
				offset = gamescript.Vec2{math.max(0, (draw_space.x - metrics.dest_size.x) / 4), math.max(0,
					(draw_space.y - metrics.dest_size.y) / 4)}
				scale = metrics.scale / 2
				linear = if cg.fullscreen_blend_mode in ['Normal', 'LinearStretch'] {
					cg.fullscreen_blend_mode == 'LinearStretch'
				} else {
					size.y > 240
				}
			}
			source :=
				gamescript.Rect{gallery.horizontal.value, gallery.vertical.value, size.x, size.y}
			e.draw_gallery_layer(assets.load(base)!, source, offset, scale, linear)
			for layer in cg.additional_layers {
				e.draw_gallery_layer(assets.load('pictures/' + layer)!, source, offset, scale,
					linear)
			}
		}
	} else {
		assets.fonts.draw_centered(e.renderer, locale.twm_text('gallery_empty_message'), p.x +
			w.content_size.x / 2, p.y + w.content_size.y / 2, FontPaint{ ...twm_font, raw_os: true, color: twm_color(theme.primary,
			255) })
	}
	e.draw_twm_slider(mut assets, gallery.horizontal, p, locale, theme)!
	e.draw_twm_slider(mut assets, gallery.vertical, p, locale, theme)!
	e.draw_twm_setting_button(mut assets, gallery.chooser_area().translated(p), gallery_caption(gallery,
		locale), gallery.images.len > 0, theme)!
	if w.maximized {
		e.draw_twm_button(mut assets, .maximize, gallery.exit_fullscreen_area(), theme)!
	}
}

fn (e Exporter) draw_gallery_layer(tex GameTexture, frame gamescript.Rect, p gamescript.Vec2, scale f32, linear bool) {
	w := math.min(frame.w, tex.w - frame.x)
	h := math.min(frame.h, tex.h - frame.y)
	if w <= 0 || h <= 0 { return }
	from := SdlRect{frame.x, frame.y, w, h}
	to := SdlFloatRect{f32(p.x), f32(p.y), f32(w) * scale, f32(h) * scale}
	mut previous := int(C.SDL_ScaleModeNearest)
	C.SDL_GetTextureScaleMode(tex.texture, &previous)
	C.SDL_SetTextureScaleMode(tex.texture, if linear {
		C.SDL_ScaleModeLinear
	} else {
		C.SDL_ScaleModeNearest
	})
	C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetTextureAlphaMod(tex.texture, 255)
	C.SDL_SetTextureColorMod(tex.texture, 255, 255, 255)
	C.SDL_RenderCopyF(e.renderer, tex.texture, voidptr(&from), voidptr(&to))
	C.SDL_SetTextureScaleMode(tex.texture, previous)
}
