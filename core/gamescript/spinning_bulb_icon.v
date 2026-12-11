module gamescript

import math

pub struct SpinningBulbIcon {
pub mut:
	frame_timer   int
	frame_index   int
	light_cycle   int
	light_opacity u8   = 128
	source        Rect = Rect{0, 0, 48, 48}
}

pub fn (mut b SpinningBulbIcon) tick() {
	b.frame_timer++
	if b.frame_timer >= 3 {
		b.frame_timer = 0
		b.frame_index = (b.frame_index + 1) % 24
	}
	b.source.x = 48 * (b.frame_index % 5)
	b.source.y = 48 * (b.frame_index / 5)
	b.light_cycle = (b.light_cycle + 1) % 60
	b.light_opacity = u8(128 + 127 * (math.sin(f64(f32(b.light_cycle) / 60) * 2 * math.pi) + 1) / 2)
}

pub fn (b SpinningBulbIcon) light_alpha(alpha u8) u8 {
	return u8(int(b.light_opacity) * int(alpha) / 255)
}
