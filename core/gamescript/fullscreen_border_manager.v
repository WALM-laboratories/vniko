module gamescript

pub struct FullscreenBorderManager {
pub mut:
	colors   map[int]GameColor
	map_id   int = -1
	current  GameColor
	previous GameColor
	next     GameColor
	timer    int
	shifting bool
}

pub fn (mut b FullscreenBorderManager) load(data BorderColorsData) {
	b.colors.clear()
	for item in data.map_colors {
		for id in item.maps {
			b.colors[id] = item.color
		}
	}
}

fn (b FullscreenBorderManager) color_for(id int) GameColor {
	return b.colors[id] or { b.colors[1] or { color_black } }
}

pub fn (mut b FullscreenBorderManager) tick(id int) {
	if b.map_id < 0 {
		b.map_id = id
		b.current = b.color_for(id)
	}
	if b.map_id != id {
		b.map_id = id
		b.next = b.color_for(id)
		if !b.current.equals(b.next) {
			b.previous = b.current
			b.timer = 0
			b.shifting = true
		}
	}
	if b.shifting {
		b.timer++
		if b.timer >= 120 {
			b.current = b.next
			b.shifting = false
		} else {
			r := f32(b.timer) / 120
			b.current = GameColor{u8(approach_int(int(b.next.r), int(b.previous.r), r)), u8(approach_int(int(b.next.g),
				int(b.previous.g), r)), u8(approach_int(int(b.next.b), int(b.previous.b), r)), 255}
		}
	}
}

pub fn (mut b FullscreenBorderManager) shift_instantly(id int) {
	if b.map_id != id {
		b.map_id = id
		b.current = b.color_for(id)
	}
	if b.shifting {
		b.current = b.next
		b.shifting = false
	}
}
