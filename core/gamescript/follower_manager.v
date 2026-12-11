// Source: src/Map/FollowerManager.cs. Entity identifiers supplied by the caller.
module gamescript

pub struct FollowerManager {
pub mut:
	party  []FollowerType
	active []Follower
}

pub fn follower_sheet(kind FollowerType) ?string {
	return match kind {
		.alula { 'green_npc_alula' }
		.rue { 'red_rue' }
		.plight { 'red_lamplighter' }
		.cedric { 'green_npc_cedric' }
		.proto { 'blue_npc_prototype' }
		else { none }
	}
}

pub fn (mut m FollowerManager) add(kind FollowerType, id int, player FollowerState) {
	if kind in m.party { return }
	mut target := player
	mut target_id := -1
	if m.active.len > 0 {
		target = m.active.last().state
		target_id = m.active.last().id
	}
	m.party << kind
	m.active << new_follower(kind, id, target_id, target)
}

pub fn (mut m FollowerManager) remove(kind FollowerType) {
	index := m.party.index(kind)
	if index >= 0 { m.party.delete(index) }
	for i in 0 .. m.active.len {
		if m.active[i].kind != kind { continue
		 }
		if i + 1 < m.active.len {
			mut previous := m.active[i]
			m.active[i + 1].inherit(mut previous)
		}
		m.active.delete(i)
		break
	}
}

pub fn (mut m FollowerManager) load(party []FollowerType) {
	m.party = party.clone()
	m.active.clear()
}

pub fn (mut m FollowerManager) spawn(ids []int, player FollowerState) ! {
	if ids.len != m.party.len { return error('follower id count mismatch') }
	party := m.party.clone()
	m.party.clear()
	m.active.clear()
	for i, kind in party {
		m.add(kind, ids[i], player)
	}
}

pub fn (mut m FollowerManager) tick(player FollowerState) {
	m.tick_wrapped(player, Vec2{})
}

// Follow the player and then each preceding follower in party order.
// A zero map extent means no wrapping.
pub fn (mut m FollowerManager) tick_wrapped(player FollowerState, extent Vec2) {
	mut target := player
	for mut f in m.active {
		f.tick(target)
		mut pos := f.state.pos
		if extent.x > 0 {
			if pos.x < 0 { pos.x += extent.x }
			else if pos.x > extent.x { pos.x -= extent.x }
		}
		if extent.y > 0 {
			if pos.y < 0 { pos.y += extent.y }
			else if pos.y > extent.y { pos.y -= extent.y }
		}
		f.state = FollowerState{f.state.frame, pos, f.state.direction}
		target = f.state
	}
}

pub fn (m FollowerManager) in_party(kind FollowerType) bool {
	return m.active.any(it.kind == kind)
}

fn follower_kind(id int) !FollowerType {
	return match id {
		2 { FollowerType.alula }
		3 { FollowerType.rue }
		6 { FollowerType.plight }
		7 { FollowerType.cedric }
		8 { FollowerType.proto }
		else { return error('unknown follower ${id}') }
	}
}

// Runtime-only IDs are disjoint from map event IDs; the saved party is
// unchanged and remains the authority for event conditions and save files.
fn follower_runtime_id(kind FollowerType) int {
	return -100 - int(kind)
}

pub fn (mut w GameWorld) change_follower(id int, add bool) ! {
	kind := follower_kind(id)!
	if add {
		if id !in w.followers {
			w.followers << id
		}
		w.follower_manager.add(kind, follower_runtime_id(kind), follower_state(w.player.entity))
	} else {
		w.followers = w.followers.filter(it != id)
		w.follower_manager.remove(kind)
	}
}

// Map transfer and restore discard the previous map's position history.
// Actor 1 is Niko, not a separate follower; tolerate it in older saves.
pub fn (mut w GameWorld) spawn_followers() ! {
	mut manager := FollowerManager{}
	for id in w.followers {
		if id == int(FollowerType.niko) { continue }
		kind := follower_kind(id)!
		manager.add(kind, follower_runtime_id(kind), follower_state(w.player.entity))
	}
	w.follower_manager = manager
}

pub fn (mut w GameWorld) tick_followers() {
	extent := if w.tilemap.wrapping {
		w.tilemap.size * w.tilemap.tile_size.scale(entity_pixel_scale)
	} else {
		Vec2{}
	}
	w.follower_manager.tick_wrapped(follower_state(w.player.entity), extent)
}
