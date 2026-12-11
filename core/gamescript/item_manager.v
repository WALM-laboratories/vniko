module gamescript

pub const inventory_size = 81
pub const item_combo_event = 1
pub const clover_item_id = 58

pub struct ItemManager {
pub mut:
	data            map[int]ItemData
	inventory       []bool = []bool{len: inventory_size}
	displayed       []int
	state           MenuState
	opacity         int
	first_index     int
	cursor_index    int = -1
	current_item    int = -1
	cursor_timer    int
	cursor_alpha    f32 = 0.5
	arrow_timer     int
	displace_arrows bool
	combo_selection Vec2 = Vec2{-1, -1}
	flash_opacity   int
	flash_wait      int  = 160
	flash_fade_in   bool = true
}

pub fn new_item_manager(data []ItemData) ItemManager {
	mut m := ItemManager{}
	for item in data {
		m.data[item.id] = item
	}
	return m
}

pub fn item_combination(a int, b int) int {
	if a < 0 || a >= inventory_size || b < 0 || b >= inventory_size { return 0 }
	lo := if a < b { a } else { b }
	hi := if a < b { b } else { a }
	return match lo * 100 + hi {
		304 { 5 }
		809 { 10 }
		1012 { 13 }
		113 { 14 }
		112 { 102 }
		1620 { 17 }
		1122 { 101 }
		1522 { 16 }
		1118 { 103 }
		1119 { 103 }
		118 { 104 }
		119 { 104 }
		2526 { 30 }
		2756 { 57 }
		3236 { 33 }
		3738 { 32 }
		3637 { 100 }
		4446 { 52 }
		4653 { 51 }
		4445 { 53 }
		4461 { 71 }
		4462 { 72 }
		4463 { 73 }
		4464 { 74 }
		4465 { 75 }
		4466 { 54 }
		4467 { 77 }
		4468 { 78 }
		4469 { 79 }
		4470 { 80 }
		4552 { 51 }
		5261 { 61 }
		5262 { 62 }
		5263 { 63 }
		5264 { 64 }
		5265 { 65 }
		5266 { 54 }
		5267 { 67 }
		5268 { 68 }
		5269 { 69 }
		5270 { 70 }
		else { 0 }
	}
}

pub fn (m ItemManager) has_item(id int) bool {
	return id >= 0 && id < m.inventory.len && m.inventory[id]
}

fn (mut m ItemManager) rebuild_display() {
	m.displayed.clear()
	for id, present in m.inventory {
		if present { m.displayed << id }
	}
	m.normalize_cursor()
}

fn (mut m ItemManager) normalize_cursor() {
	m.cursor_index = if m.displayed.len == 0 {
		-1
	} else {
		clamp_int(m.cursor_index, 0, m.displayed.len - 1)
	}
	if m.cursor_index < 0 {
		m.first_index = 0
		m.current_item = -1
		return
	}
	for m.cursor_index < m.first_index {
		m.first_index -= 2
	}
	for m.cursor_index >= m.first_index + 12 {
		m.first_index += 2
	}
	m.current_item = m.displayed[m.cursor_index]
}

pub fn (mut m ItemManager) set_item(id int, present bool) bool {
	if id < 0 || id >= inventory_size { return false }
	m.inventory[id] = present
	if m.state != .closed { m.rebuild_display() }
	return true
}

pub fn (mut m ItemManager) load_inventory(data []bool) ! {
	if data.len != inventory_size { return error('inventory must have 81 entries') }
	m.inventory = data.clone()
	if m.state != .closed { m.rebuild_display() }
}

pub fn (mut m ItemManager) lose_all_items() {
	for id in 0 .. inventory_size {
		if id !in [54, 79, 80] { m.inventory[id] = false }
	}
	if m.state != .closed { m.rebuild_display() }
}

pub fn (mut m ItemManager) open() {
	m.state = .opening
	m.opacity = 0
	m.cursor_alpha = 0.5
	m.rebuild_display()
}

pub fn (mut m ItemManager) close() {
	m.state = .closing
	m.opacity = 255
}

pub struct InventoryInput {
pub:
	right     bool
	left      bool
	up        bool
	down      bool
	confirm   bool
	cancel    bool
	main_menu bool
	in_script bool
}

pub struct InventoryAction {
pub:
	sounds       []string
	common_event int
	main_menu    bool
}

pub fn (mut m ItemManager) update(i InventoryInput, mut vars VariableManager) InventoryAction {
	match m.state {
		.opening {
			m.opacity = clamp_int(m.opacity + 48, 0, 255)
			if m.opacity == 255 { m.state = .open }
		}
		.closing {
			m.opacity = clamp_int(m.opacity - 48, 0, 255)
			if m.opacity == 0 {
				m.state = .closed
				m.displayed.clear()
			}
		}
		.open {
			m.arrow_timer++
			if m.arrow_timer >= 20 {
				m.arrow_timer = 0
				m.displace_arrows = !m.displace_arrows
			}
			m.cursor_timer = (m.cursor_timer + 1) % 32
			delta := 16 - m.cursor_timer
			m.cursor_alpha = 0.5 + f32(if delta < 0 { -delta } else { delta }) / 32
			if i.in_script { return InventoryAction{} }
			m.combo_selection = Vec2{-1, -1}
			old := m.cursor_index
			if i.right {
				m.cursor_index++
			} else if i.left {
				m.cursor_index--
			}
			if i.up {
				m.cursor_index -= 2
			} else if i.down {
				m.cursor_index += 2
			}
			m.normalize_cursor()
			mut sounds := []string{}
			if old != m.cursor_index { sounds << 'menu_cursor' }
			if i.confirm {
				if m.current_item < 0 {
					sounds << 'menu_buzzer'
					return InventoryAction{
						sounds: sounds
					}
				}
				id := m.current_item
				item := m.data[id] or { return InventoryAction{
					sounds: ['menu_buzzer']
				} }
				if item.common_event_id > 0 {
					sounds << 'menu_decision'
					return InventoryAction{
						sounds:       sounds
						common_event: item.common_event_id
					}
				}
				active := vars.get_variable(1)
				if id == active {
					vars.set_variable(1, 0)
					sounds << 'menu_cancel'
				} else {
					sounds << 'menu_decision'
					if active == 0 {
						vars.set_variable(1, id)
					} else {
						m.combo_selection = if active > id {
							Vec2{id, active}
						} else {
							Vec2{active, id}
						}
						vars.set_variable(2, item_combination(active, id))
						vars.set_variable(1, 0)
						return InventoryAction{
							sounds:       sounds
							common_event: item_combo_event
						}
					}
				}
			} else if i.cancel {
				m.close()
				sounds << 'menu_cancel'
			} else if i.main_menu {
				m.close()
				return InventoryAction{
					sounds:    sounds
					main_menu: true
				}
			}
			return InventoryAction{
				sounds: sounds
			}
		}
		else {}
	}

	return InventoryAction{}
}

pub fn (mut m ItemManager) update_selected_icon(active int) {
	if active != clover_item_id { return }
	if m.flash_wait > 0 {
		m.flash_wait--
		return
	}
	if m.flash_fade_in {
		m.flash_opacity = clamp_int(m.flash_opacity + 6, 0, 255)
		if m.flash_opacity == 255 {
			m.flash_fade_in = false
			m.flash_wait = 40
		}
	} else {
		m.flash_opacity = clamp_int(m.flash_opacity - 6, 0, 255)
		if m.flash_opacity == 0 {
			m.flash_fade_in = true
			m.flash_wait = 160
		}
	}
}

pub struct InventorySlot {
pub:
	item     ItemData
	position Vec2
	selected bool
	equipped bool
}

pub fn (m ItemManager) visible_slots(active int) []InventorySlot {
	mut result := []InventorySlot{}
	for i in 0 .. 12 {
		index := m.first_index + i
		if index >= m.displayed.len { break
		 }
		id := m.displayed[index]
		item := m.data[id] or { continue }
		result << InventorySlot{
			item:     item
			position: Vec2{16 + i % 2 * 152, 56 + i / 2 * 16}
			selected: index == m.cursor_index
			equipped: id == active || id == m.combo_selection.x || id == m.combo_selection.y
		}
	}
	return result
}
