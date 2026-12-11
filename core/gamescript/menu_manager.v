module gamescript

pub enum GameMenu {
	inventory
	main
	fast_travel
	settings
	george
	debug_save
	debug_flag
	debug_var
}
pub enum MenuOperation {
	open
	close
	update
}
pub struct MenuRequest {
pub:
	menu      GameMenu
	operation MenuOperation
}

// Owns selection, not menu objects. The caller dispatches requests to its one
// instance of each menu and supplies their current open states after updates.
pub struct MenuManager {
pub mut:
	current ?GameMenu
	next    ?GameMenu
}

pub fn (mut m MenuManager) show(selection GameMenu) []MenuRequest {
	if current := m.current {
		if current == selection {
			m.next = none
			return []MenuRequest{}
		}
		m.next = selection
		return [MenuRequest{ menu: current, operation: .close },
			MenuRequest{ menu: selection, operation: .open }]
	}
	m.next = selection
	return [MenuRequest{ menu: selection, operation: .open }]
}

pub fn (m MenuManager) updates() []MenuRequest {
	mut out := []MenuRequest{}
	if current := m.current { out << MenuRequest{
			menu:      current
			operation: .update
		} }
	if next := m.next { out << MenuRequest{
			menu:      next
			operation: .update
		} }
	return out
}

pub fn (mut m MenuManager) settle(current_open bool, in_script bool, title_open bool, debug_button bool, inventory_button bool, main_button bool) []MenuRequest {
	if m.current != none && current_open { return []MenuRequest{} }
	if next := m.next {
		m.current = next
		m.next = none
		return []MenuRequest{}
	}
	m.current = none
	if !in_script && !title_open {
		if debug_button { return m.show(.debug_var) }
		if inventory_button { return m.show(.inventory) }
		if main_button { return m.show(.main) }
	}
	return []MenuRequest{}
}

pub fn (m MenuManager) is_open(current_open bool, next_open bool) bool {
	return (m.current != none && current_open) || (m.next != none && next_open)
}
