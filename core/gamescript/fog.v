// Source: src/Map/Fog.cs
module gamescript

pub struct Fog {
pub mut:
	source_image_name string
	size              Vec2
	hue               int
	opacity           f32
	blend             BlendMode
	scroll_x          f32
	scroll_y          f32
	offset_x          f32
	offset_y          f32
}

pub fn new_fog(image_name string, size Vec2, hue int, opacity f32, blend BlendMode, scroll_x int, scroll_y int) Fog {
	return Fog{
		source_image_name: image_name
		size:              size
		hue:               hue
		opacity:           opacity
		blend:             blend
		scroll_x:          f32(scroll_x) / 8
		scroll_y:          f32(scroll_y) / 8
	}
}

pub fn (mut f Fog) update() {
	f.offset_x += f.scroll_x
	f.offset_y += f.scroll_y
	if f.offset_x < 0 {
		f.offset_x += f32(f.size.x)
	} else if f.offset_x > f32(f.size.x) {
		f.offset_x -= f32(f.size.x)
	}
	if f.offset_y < 0 {
		f.offset_y += f32(f.size.y)
	} else if f.offset_y > f32(f.size.y) {
		f.offset_y -= f32(f.size.y)
	}
}

pub fn (f Fog) draw_state(cam_pos Vec2, tone GameTone) ?TiledDraw {
	if f.size.x <= 0 || f.size.y <= 0 { return none }
	mut x := (-cam_pos.x * 2 + int(f.offset_x)) % f.size.x
	mut y := (-cam_pos.y * 2 + int(f.offset_y)) % f.size.y
	if x > 0 { x -= f.size.x }
	if y > 0 { y -= f.size.y }
	return TiledDraw{
		asset:   f.source_image_name
		offset:  Vec2{x, y}
		source:  Rect{0, 0, f.size.x, f.size.y}
		opacity: f.opacity
		blend:   f.blend
		tone:    tone
		hue:     f.hue
		scale:   1
	}
}
