module gamescript

pub struct AbstractMenu {
pub mut:
	state            MenuState
	fade_timer       int
	background_alpha int
}

pub fn (m AbstractMenu) is_open() bool {
	return m.state != .closed
}

pub fn (mut m AbstractMenu) fade(current int, end int, fade_in bool) {
	start := if fade_in { 0 } else { 180 }
	target := if fade_in { 180 } else { 0 }
	m.background_alpha = if current >= end { target } else { ease_in(start, target, current, end) }
}

pub fn (m AbstractMenu) background_color() GameColor {
	return GameColor{0, 0, 0, u8(m.background_alpha)}
}
