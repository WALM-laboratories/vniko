module gamescript

pub struct JournalWindow {
pub mut:
	window        TWMWindow = TWMWindow{
		icon:            'clover'
		content_size:    Vec2{400, 300}
		show_background: false
		buttons:         [TWMWindowButtonType.close, .minimize]
	}
	picture_id    string = 'default'
	clovers       map[string]CloverLocation
	picture_held  bool
	picture_mouse Vec2
}

pub fn (j JournalWindow) asset() string {
	return 'the_world_machine/journal/' + j.picture_id
}

pub fn (mut j JournalWindow) set_picture(id string) bool {
	if id == '' { return false }
	j.picture_id = id
	return true
}

pub fn (j JournalWindow) draw_pos() Vec2 {
	c := j.clovers[j.picture_id] or { return j.window.content_origin().scale(2) }
	return j.window.content_origin().scale(2) + c.draw_offset
}

pub fn (mut j JournalWindow) align_clover(oneshot_pos Vec2, focused bool, equipped bool) {
	if !focused || !equipped { return }
	c := j.clovers[j.picture_id] or { return }
	p := c.clover_pos.div(2) + j.window.content_origin()
	target := oneshot_pos + Vec2{294, 239}
	delta := target - p
	if delta.x >= -11 && delta.x <= 11 && delta.y >= -12 && delta.y <= 12 {
		j.window.position = j.window.position +
			Vec2{clamp_int(delta.x, -1, 1), clamp_int(delta.y, -1, 1)}
	}
}

pub fn (mut j JournalWindow) update(i WindowInput, pixel_solid bool) WindowUpdate {
	result := j.window.update(i)
	if !result.consumed && !i.consumed && !j.window.minimized && pixel_solid {
		if j.picture_held {
			if i.held {
				j.window.position = j.window.position + i.mouse - j.picture_mouse
				j.picture_mouse = i.mouse
				return WindowUpdate{
					consumed: true
					cursor:   'holding'
				}
			}
			j.picture_held = false
		} else if i.clicked {
			j.picture_held = true
			j.picture_mouse = i.mouse
			return WindowUpdate{
				consumed: true
				focus:    true
				cursor:   'grabbable'
			}
		}
		return WindowUpdate{
			consumed: true
			cursor:   'grabbable'
		}
	}
	return result
}
