module gamescript

pub struct TextButton {
pub mut:
	label    string
	area     Rect = Rect{0, 0, 56, 16}
	hovering bool
	pressed  bool
}

pub fn (mut b TextButton) shift(shift Vec2) {
	b.area = b.area.translated(shift)
}

pub fn (b TextButton) pos() Vec2 {
	return b.area.xy() + Vec2{28, 8}
}

pub fn (mut b TextButton) tick(parent Vec2, i PointerInput, can_interact bool) ButtonResult {
	if !can_interact {
		b.hovering = false
		b.pressed = false
		return ButtonResult{}
	}
	b.hovering = b.area.is_vec2_in_rect(i.position - parent)
	mut activated := false
	if b.hovering && i.clicked {
		b.pressed = true
	} else if b.pressed && !i.held {
		activated = b.hovering
		b.pressed = false
	}
	return ButtonResult{
		hovered:   b.hovering
		activated: activated
	}
}
