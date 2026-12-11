module gamescript

import math

pub struct HintBox {
pub mut:
	screen_center Vec2
	lines         []string
	size          Vec2
	target        Vec2
	quadrant      Vec2
	offset_x      f32
	offset_y      f32
	drift_timer   int
	alpha         u8
	fade_out      bool
}

pub fn new_hint_box(center Vec2, lines []string, single_line_width int) HintBox {
	return HintBox{
		screen_center: center
		lines:         lines.clone()
		size:          Vec2{if lines.len <= 1 { single_line_width + 12 } else { 412 }, 12 +
			32 * lines.len}
	}
}

// Returns true once when fading out reaches zero; host handles the completion callback.
pub fn (mut h HintBox) tick(target ?Vec2, screen Vec2) bool {
	p := target or { return false }
	old := h.alpha
	if h.fade_out {
		h.alpha = u8(clamp_int(int(h.alpha) - 5, 0, 255))
	} else {
		h.alpha = u8(clamp_int(int(h.alpha) + 5, 0, 255))
		if p != Vec2{} { h.target = p }
	}
	relative := h.target - h.screen_center
	if h.quadrant.x == 0 || (!h.fade_out && (relative.x > 30 || relative.x < -30)) { h.quadrant.x = if relative.x < 0 {
			1
		} else {
			-1
		}
	 }
	if h.quadrant.y == 0 || (!h.fade_out && (relative.y > 30 || relative.y < -30)) { h.quadrant.y = if relative.y < 0 {
			1
		} else {
			-1
		}
	 }
	mut offset := h.quadrant.scale(25)
	if offset.x < 0 { offset.x -= h.size.x }
	if offset.y < 0 { offset.y -= h.size.y }
	offset.y += int(math.sin(f64(h.drift_timer) * math.pi / 90) * 6)
	offset.x = clamp_int(offset.x, 20 - h.target.x, screen.x - 20 - h.size.x - h.target.x)
	h.offset_x += (f32(offset.x) - h.offset_x) * 0.12
	h.offset_y += (f32(offset.y) - h.offset_y) * 0.12
	h.drift_timer = (h.drift_timer + 1) % 361
	return h.fade_out && old > 0 && h.alpha == 0
}

pub fn (h HintBox) bounds() Rect {
	return Rect{h.target.x + int(h.offset_x), h.target.y + int(h.offset_y), h.size.x, h.size.y}
}

pub fn (h HintBox) fade_in_complete() bool {
	return h.alpha == 255 || h.fade_out
}
