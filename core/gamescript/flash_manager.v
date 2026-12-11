// Source: src/FlashManager.cs
module gamescript

pub struct FlashManager {
mut:
	flash_color    GameColor = color_white
	flash_duration int       = 1
	remaining      int
}

pub fn (mut m FlashManager) update() {
	if m.remaining > 0 { m.remaining-- }
}

pub fn (mut m FlashManager) start_flash(color GameColor, duration int) {
	m.flash_color = color
	m.flash_duration = duration
	m.remaining = duration
}

// Renderer consumes this instead of Game1.gMan.ColorBoxBlit.
pub fn (m FlashManager) draw_state() ?FlashDraw {
	if m.remaining <= 0 || m.flash_duration <= 0 { return none }
	mut c := m.flash_color
	c.a = u8(int(c.a) * m.remaining / m.flash_duration)
	return FlashDraw{Rect{0, 0, 320, 240}, c}
}

pub struct FlashDraw {
pub:
	rect  Rect
	color GameColor
}
