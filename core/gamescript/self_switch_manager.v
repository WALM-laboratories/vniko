// Source: src/SelfSwitchManager.cs
module gamescript

pub struct SelfSwitchManager {
mut:
	switches map[string]bool
	order    []string
}

fn self_switch_id(map_file string, event_id int, switch_name string) string {
	return '${map_file}_${event_id}_${switch_name}'
}

pub fn (mut m SelfSwitchManager) set_self_switch(map_file string, event_id int, switch_name string) {
	key := self_switch_id(map_file, event_id, switch_name)
	if key !in m.switches { m.order << key }
	m.switches[key] = true
}

pub fn (mut m SelfSwitchManager) unset_self_switch(map_file string, event_id int, switch_name string) {
	key := self_switch_id(map_file, event_id, switch_name)
	m.switches.delete(key)
	m.order = m.order.filter(it != key)
}

pub fn (m SelfSwitchManager) is_self_switch_set(map_file string, event_id int, switch_name string) bool {
	return self_switch_id(map_file, event_id, switch_name) in m.switches
}

pub fn (m SelfSwitchManager) get_self_switches_data() []string {
	return m.order.clone()
}

pub fn (mut m SelfSwitchManager) load_self_switches_data(data []string) {
	m.switches.clear()
	m.order.clear()
	for key in data {
		if key !in m.switches { m.order << key }
		m.switches[key] = true
	}
}
