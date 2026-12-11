module gamescript

pub struct ChooserItem {
pub:
	key  string
	name string
}

pub struct ChooserControl {
pub mut:
	area                      Rect
	items                     []ChooserItem
	index                     int
	disabled                  bool
	show_border               bool = true
	draw_languages_as_options bool
	glitch_text               bool
	left                      IconButton
	right                     IconButton
}

pub fn new_chooser_control(pos Vec2, length int, items []ChooserItem, selected string) ChooserControl {
	mut c := ChooserControl{
		area: Rect{pos.x, pos.y, length, 16}
	}
	c.set_items(items, selected)
	c.set_position(pos)
	return c
}

pub fn (mut c ChooserControl) set_position(p Vec2) {
	c.area.x = p.x
	c.area.y = p.y
	c.left.area = Rect{p.x, p.y, 16, 16}
	c.right.area = Rect{p.x + c.area.w - 16, p.y, 16, 16}
}

pub fn (mut c ChooserControl) set_items(items []ChooserItem, selected string) {
	c.items = items.clone()
	c.index = clamp_int(c.index, 0, if items.len > 0 { items.len - 1 } else { 0 })
	if selected != '' {
		c.index = 0
		c.set_value(selected)
	}
}

pub fn (mut c ChooserControl) set_value(key string) {
	for j, it in c.items {
		if it.key == key {
			c.index = j
			return
		}
	}
}

pub fn (c ChooserControl) value() ?ChooserItem {
	if c.index < 0 || c.index >= c.items.len { return none }
	return c.items[c.index]
}

pub fn (mut c ChooserControl) step(delta int) ?ChooserItem {
	if c.disabled || c.items.len == 0 { return none }
	c.index = ((c.index + delta) % c.items.len + c.items.len) % c.items.len
	return c.items[c.index]
}

pub fn (mut c ChooserControl) tick(parent Vec2, i PointerInput, can_interact bool) ?ChooserItem {
	c.left.disabled = c.disabled || c.items.len == 0
	c.right.disabled = c.left.disabled
	l := c.left.tick(parent, i, can_interact)
	r := c.right.tick(parent, i, can_interact)
	if l.activated { return c.step(-1) }
	if r.activated { return c.step(1) }
	return none
}
