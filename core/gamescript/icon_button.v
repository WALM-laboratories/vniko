module gamescript

pub struct PointerInput {
pub:
	position Vec2
	clicked  bool
	held     bool
	scroll   int // wheel units, 120 per notch
}

pub struct ButtonResult {
pub:
	hovered   bool
	activated bool
	blocked   bool
}

pub struct IconButton {
pub mut:
	icon           string
	area           Rect
	disabled       bool
	clickable      bool = true
	repeat_trigger int  = 20
	repeat_delay   int
	border_width   int
	tint           bool = true
	hovering       bool
	pressed        bool
	repeating      bool
	repeat_timer   int
}

pub fn (mut b IconButton) tick(parent Vec2, i PointerInput, can_interact bool) ButtonResult {
	if !can_interact {
		b.hovering = false
		b.repeating = false
		b.repeat_timer = 0
		b.pressed = false
		return ButtonResult{}
	}
	b.hovering = b.area.is_vec2_in_rect(i.position - parent)
	mut activated := false
	if b.hovering && b.clickable && !b.disabled && i.clicked {
		b.pressed = true
		b.repeating = false
	} else if b.pressed {
		if !i.held {
			activated = b.hovering && !b.repeating && b.clickable && !b.disabled
			b.pressed = false
			b.repeat_timer = 0
		} else if b.repeat_delay > 0 && b.hovering && !b.disabled && b.clickable {
			b.repeat_timer++
			n := if b.repeating { b.repeat_delay } else { b.repeat_trigger }
			if b.repeat_timer > n {
				activated = true
				b.repeat_timer = 0
				b.repeating = true
			}
		}
	}
	return ButtonResult{
		hovered:   b.hovering
		activated: activated
		blocked:   b.hovering && b.disabled && b.clickable
	}
}
