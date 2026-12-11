module gamescript

import math

pub struct SliderControl {
pub mut:
	label          string
	suffix         string
	pos            Vec2
	length         int
	vertical       bool
	use_buttons    bool = true
	min            int
	max            int = 1
	value          int
	increment      int = 1
	drag_increment int
	active         bool = true
	scroll_zone    ?Rect
	area           Rect
	scroll_area    Rect
	left           IconButton
	right          IconButton
	grabbed        bool
	grab_offset    Vec2
}

pub fn new_slider_control(label string, min int, max int, pos Vec2, length int, buttons bool, vertical bool) SliderControl {
	mut s := SliderControl{
		label:       label
		min:         min
		max:         if max >= min { max } else { min }
		value:       min
		pos:         pos
		length:      length
		use_buttons: buttons
		vertical:    vertical
	}
	s.layout()
	return s
}

pub fn (mut s SliderControl) layout() {
	offset := if s.label == '' { 0 } else { 16 }
	s.area = if s.vertical {
		Rect{s.pos.x + 6, s.pos.y, 4, s.length}
	} else {
		Rect{s.pos.x, s.pos.y + offset + 6, s.length, 4}
	}
	s.scroll_area = Rect{s.pos.x, s.pos.y, 16, s.length}
	if s.use_buttons {
		if s.vertical {
			s.area.y += 16
			s.area.h -= 32
			s.left.area = Rect{s.pos.x, s.pos.y, 16, 16}
			s.right.area = Rect{s.pos.x, s.pos.y + s.length - 16, 16, 16}
		} else {
			s.area.x += 16
			s.area.w -= 32
			s.left.area = Rect{s.pos.x, s.pos.y + offset, 16, 16}
			s.right.area = Rect{s.pos.x + s.length - 16, s.pos.y + offset, 16, 16}
		}
		s.left.repeat_delay = 6
		s.right.repeat_delay = 6
	}
}

pub fn (s SliderControl) knob() Vec2 {
	ratio := if s.max > s.min { f32(s.value - s.min) / f32(s.max - s.min) } else { f32(0) }
	return if s.vertical {
		Vec2{s.area.x - 6, s.area.y + int(f32(s.area.h - 16) * ratio)}
	} else {
		Vec2{s.area.x + int(f32(s.area.w - 16) * ratio), s.area.y - 6}
	}
}

pub fn (mut s SliderControl) step(delta int) {
	s.value = clamp_int(s.value + delta * s.increment, s.min, s.max)
}

pub struct SliderResult {
pub:
	consumed bool
	changed  bool
	value    int
}

pub fn (mut s SliderControl) tick(parent Vec2, i PointerInput, can_interact bool) SliderResult {
	old := s.value
	if !s.active { return SliderResult{
			value: old
		} }
	if !i.held || !can_interact { s.grabbed = false }
	mut used := !can_interact
	if s.use_buttons {
		l := s.left.tick(parent, i, can_interact)
		r := s.right.tick(parent, i, can_interact)
		if l.activated { s.step(-1) }
		if r.activated { s.step(1) }
		used = used || l.hovered || r.hovered
	}
	if !used {
		if s.grabbed {
			used = true
			mouse := i.position - s.grab_offset - parent - s.area.xy()
			distance := if s.vertical { mouse.y } else { mouse.x }
			travel := if s.vertical { s.area.h - 16 } else { s.area.w - 16 }
			if travel > 0 {
				mut val := s.min + int(math.ceil(f64(distance) / f64(travel) * f64(s.max - s.min)))
				n := if s.drag_increment > 0 { s.drag_increment } else { s.increment }
				if n > 1 { val -= val % n }
				s.value = clamp_int(val, s.min, s.max)
			}
		} else {
			p := s.knob() + parent
			if (Rect{p.x, p.y, 16, 16}).is_vec2_in_rect(i.position) {
				used = true
				if i.clicked {
					s.grabbed = true
					s.grab_offset = i.position - p
				}
			}
			if s.vertical {
				mut over := s.scroll_area.translated(parent).is_vec2_in_rect(i.position)
				if zone := s.scroll_zone {
					over = over || zone.translated(parent).is_vec2_in_rect(i.position)
				}
				if over && i.scroll != 0 {
					n := (if i.scroll < 0 { -i.scroll } else { i.scroll })
					s.step(if i.scroll < 0 { (n + 119) / 120 } else { -(n + 119) / 120 })
				}
			}
		}
	}
	return SliderResult{
		consumed: used
		changed:  s.value != old
		value:    s.value
	}
}
