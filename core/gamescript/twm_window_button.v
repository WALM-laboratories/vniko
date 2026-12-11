module gamescript

pub struct TWMWindowButton {
pub mut:
	kind   TWMWindowButtonType
	button IconButton
}

pub fn new_twm_window_button(kind TWMWindowButtonType, pos Vec2) TWMWindowButton {
	return TWMWindowButton{
		kind:   kind
		button: IconButton{
			area: Rect{pos.x, pos.y, 16, 16}
		}
	}
}

pub fn (b TWMWindowButton) source() Rect {
	return Rect{int(b.kind) * 16, 0, 16, 16}
}

pub fn (mut b TWMWindowButton) tick(parent Vec2, i PointerInput, can_interact bool) ButtonResult {
	return b.button.tick(parent, i, can_interact)
}
