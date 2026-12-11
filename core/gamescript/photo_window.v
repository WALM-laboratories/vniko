module gamescript

pub struct PhotoWindow {
pub mut:
	window        TWMWindow
	asset         string
	scale         int = 1
	picture_held  bool
	picture_mouse Vec2
}

pub fn new_photo_window(source string, title string, scale int, texture_size Vec2) !PhotoWindow {
	if scale != 1 && scale != 2 { return error('unsupported photo scale') }
	return PhotoWindow{
		asset:  'the_world_machine/photos/' + source
		scale:  scale
		window: TWMWindow{
			icon:            'photo'
			title:           title
			content_size:    texture_size.div(2 / scale)
			buttons:         [TWMWindowButtonType.close, .minimize]
			show_background: true
		}
	}
}

pub fn (p PhotoWindow) same_content(other PhotoWindow) bool {
	return p.asset == other.asset
}

pub fn (mut p PhotoWindow) update(i WindowInput) WindowUpdate {
	result := p.window.update(i)
	if result.consumed || i.consumed || p.window.minimized {
		p.picture_held = false
		return result
	}
	local := i.mouse - p.window.content_origin()
	if local.x < 0 || local.y < 0 || local.x >= p.window.content_size.x
		|| local.y >= p.window.content_size.y {
		return result
	}
	if p.picture_held {
		if i.held {
			p.window.position = p.window.position + i.mouse - p.picture_mouse
			p.picture_mouse = i.mouse
			return WindowUpdate{
				consumed: true
				cursor:   'holding'
			}
		}
		p.picture_held = false
	} else if i.clicked {
		p.picture_held = true
		p.picture_mouse = i.mouse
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
