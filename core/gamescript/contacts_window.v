module gamescript

// Contacts metadata is supplied in catalog order. Rendering and localization are host work.
pub struct ContactsWindow {
pub mut:
	window     TWMWindow
	profiles   []CharProfileInfo
	index      int
	face_index int
	walk_timer int
	textbox    TWMTextbox
}

pub fn new_contacts_window(catalog []CharProfileInfo, unlocked []string) ContactsWindow {
	mut w := ContactsWindow{
		window:  TWMWindow{
			icon:         'contacts'
			title:        'contacts_app'
			content_size: Vec2{424, 276}
			buttons:      [.close, .minimize]
		}
		textbox: new_twm_textbox(Rect{4, 46, 240, 140}, 12, 4) or { panic(err) }
	}
	w.update_profiles(catalog, unlocked)
	return w
}

pub fn (mut w ContactsWindow) update_profiles(catalog []CharProfileInfo, unlocked []string) {
	old := if p := w.current() { p.unlock_id } else { '' }
	w.profiles = catalog.filter(it.unlock_id in unlocked)
	w.index = 0
	for i, p in w.profiles {
		if p.unlock_id == old {
			w.index = i
			break
		}
	}
	w.face_index = 0
}

pub fn (w ContactsWindow) current() ?CharProfileInfo {
	return w.profiles[w.index] or { return none }
}

pub fn (mut w ContactsWindow) select(index int) bool {
	if index < 0 || index >= w.profiles.len { return false }
	w.index = index
	w.face_index = 0
	w.textbox.set_lines([]string{})
	return true
}

pub fn (mut w ContactsWindow) next_face() {
	p := w.current() or { return }
	if p.facepics.len > 0 { w.face_index = (w.face_index + 1) % p.facepics.len }
}

pub fn (w ContactsWindow) face_asset() string {
	p := w.current() or { return '' }
	return 'facepics/' + (p.facepics[w.face_index] or { return '' })
}

pub fn (mut w ContactsWindow) tick_animation() {
	w.walk_timer = (w.walk_timer + 1) % 48
}

pub const contacts_chooser_area = Rect{4, 6, 416, 16}
pub const contacts_face_area = Rect{6, 222, 48, 48}

pub fn (w ContactsWindow) walk_sprites(texture_size Vec2) []SpriteDraw {
	p := w.current() or { return [] }
	size := if p.single_sprite { texture_size } else { texture_size.div(4) }
	y := w.window.content_size.y - 4 - clamp_int((52 - size.y) / 2, 0, 52) - size.y
	mut out := []SpriteDraw{}
	count := if p.single_sprite { 1 } else { 4 }
	for i in 0 .. count {
		frame := if p.single_sprite || !p.walk_animation { 0 } else { clamp_int(w.walk_timer / 12, 0, 3) }
		out << SpriteDraw{
			asset:    'npc/' + p.walksprite_id
			position: Vec2{66 + i * (size.x + 10), y}
			source:   Rect{frame * size.x, i * size.y, size.x, size.y}
		}
	}
	return out
}
