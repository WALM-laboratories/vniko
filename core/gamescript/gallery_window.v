module gamescript

import math

pub struct GalleryWindow {
pub mut:
	window              TWMWindow
	images              []GalleryInfo
	index               int
	glitched            bool
	remembered_position Vec2
	horizontal          SliderControl
	vertical            SliderControl
	image_size          Vec2
}

pub fn new_gallery_window(catalog []GalleryInfo, unlocked []string, glitched bool) GalleryWindow {
	mut g := GalleryWindow{
		window:     TWMWindow{
			icon:         'gallery'
			title:        'gallery_app'
			content_size: Vec2{320, 264}
			buttons:      [.close, .maximize, .minimize]
		}
		glitched:   glitched
		horizontal: new_slider_control('', 0, 0, Vec2{}, 100, true, false)
		vertical:   new_slider_control('', 0, 0, Vec2{}, 100, true, true)
	}
	for id in unlocked {
		g.add_image(catalog, id)
		if glitched { break
		 }
	}
	g.horizontal.drag_increment = 1
	g.vertical.drag_increment = 1
	g.index = 0
	return g
}

pub fn (mut g GalleryWindow) add_image(catalog []GalleryInfo, id string) {
	if g.glitched && g.images.len > 0 { return }
	previous := g.current()
	for c in catalog {
		if c.image_id != id { continue
		 }
		if c.additional_layers.len <= 1 {
			g.images << c
		} else {
			for i, layer in c.additional_layers {
				g.images << GalleryInfo{
					image_id:          c.image_id
					display_name:      c.display_name
					display_order:     c.display_order + i
					scale:             c.scale
					additional_layers: [layer]
				}
			}
		}
		break
	}
	g.images.sort(a.display_order < b.display_order)
	if p := previous {
		for i, img in g.images {
			if img.image_id == p.image_id && img.additional_layers == p.additional_layers {
				g.index = i
				break
			}
		}
	}
}

pub fn (g GalleryWindow) current() ?GalleryInfo {
	return g.images[g.index] or { return none }
}

pub fn (mut g GalleryWindow) select(index int) bool {
	if index < 0 || index >= g.images.len { return false }
	g.index = index
	return true
}

pub struct GalleryMetrics {
pub:
	image_size  Vec2
	source_size Vec2
	dest_size   Vec2
	scale       f32
}

pub fn gallery_fullscreen_metrics(c GalleryInfo, image Vec2, screen Vec2) !GalleryMetrics {
	space := Vec2{screen.x - if c.fit_horizontal { 16 } else { 0 }, screen.y - 40}.scale(2)
	if space.x <= 0 || space.y <= 0 || image.x <= 0 || image.y <= 0 {
		return error('invalid gallery dimensions')
	}
	horizontal := c.fit_horizontal
		|| (f32(space.x) / space.y < 1.33 && f32(image.x) / image.y < 1.4)
	scale := if horizontal { f32(space.x) / image.x } else { f32(space.y) / image.y }
	source := if horizontal {
		Vec2{image.x, clamp_int(int(space.y / scale), 0, image.y)}
	} else {
		Vec2{clamp_int(int(space.x / scale), 0, image.x), image.y}
	}
	return GalleryMetrics{
		image_size:  image
		source_size: source
		dest_size:   Vec2{int(image.x * scale), int(image.y * scale)}
		scale:       scale
	}
}

pub fn (mut g GalleryWindow) configure(image Vec2, screen Vec2) ! {
	g.image_size = image
	c := g.current() or {
		g.horizontal.active = false
		g.vertical.active = false
		g.window.title = 'gallery_app'
		g.window.content_size = if g.window.maximized { screen } else { Vec2{320, 264} }
		g.position_scrollbars()
		return
	}
	mut view := if c.has_custom_window_size() { c.override_window_size } else { Vec2{320, 240} }
	mut size := image
	if g.window.maximized {
		m := gallery_fullscreen_metrics(c, image, screen)!
		size = m.image_size
		view = m.source_size
	} else {
		if c.scale <= 0 || c.scale > 2 { return error('unsupported gallery scale') }
		size = image.div(2 / c.scale)
		if c.oversize { size = Vec2{320, 240} }
	}
	g.horizontal.max = clamp_int(size.x - view.x, 0, 2147483647)
	g.vertical.max = clamp_int(size.y - view.y, 0, 2147483647)
	g.horizontal.active = g.horizontal.max > 0
	g.vertical.active = g.vertical.max > 0
	g.horizontal.value = clamp_int(int(c.scrollbar_x * g.horizontal.max), 0, g.horizontal.max)
	g.vertical.value = clamp_int(int(c.scrollbar_y * g.vertical.max), 0, g.vertical.max)
	g.horizontal.increment = clamp_int(g.horizontal.max / 10, 1, 2147483647)
	g.vertical.increment = clamp_int(g.vertical.max / 10, 1, 2147483647)
	g.window.content_size = if g.window.maximized { screen } else { view +
			Vec2{if g.vertical.active { 16 } else { 0 }, 24 +
			if g.horizontal.active { 16 } else { 0 }}
	 }
	g.window.title = 'gallery_app - ' + if g.glitched { '???' } else { c.display_name }
	g.position_scrollbars()
}

fn (mut g GalleryWindow) position_scrollbars() {
	s := g.window.content_size
	if g.window.maximized {
		g.horizontal.length = math.min(320, s.x)
		g.vertical.length = math.min(320, s.y)
		g.horizontal.pos = Vec2{(s.x - g.horizontal.length) / 2, s.y - 16}
		g.vertical.pos = Vec2{s.x - 16, (s.y - g.vertical.length) / 2}
		g.vertical.scroll_zone = Rect{0, 0, s.x, s.y - 40}
	} else {
		g.horizontal.pos = Vec2{0, s.y - 16}
		g.vertical.pos = Vec2{s.x - 16, 0}
		g.horizontal.length = s.x - if g.vertical.active { 16 } else { 0 }
		g.vertical.length = s.y - if g.horizontal.active { 16 } else { 0 }
		g.vertical.scroll_zone = Rect{0, 0, s.x, s.y - 24}
	}
	g.horizontal.layout()
	g.vertical.layout()
}

pub fn (g GalleryWindow) chooser_area() Rect {
	s := g.window.content_size
	return if g.window.maximized {
		Rect{(s.x - 240) / 2, s.y - 36, 240, 16}
	} else {
		Rect{40, 244, 240, 16}
	}
}

pub fn (g GalleryWindow) exit_fullscreen_area() Rect {
	chooser := g.chooser_area()
	return Rect{chooser.x + 250, chooser.y, 16, 16}
}

pub fn (mut g GalleryWindow) toggle_fullscreen(image Vec2, screen Vec2) ! {
	g.window.toggle_maximize()
	if g.window.maximized {
		g.remembered_position = g.window.position
		g.window.position = Vec2{}
	} else {
		g.window.position = g.remembered_position
	}
	g.configure(image, screen)!
}
