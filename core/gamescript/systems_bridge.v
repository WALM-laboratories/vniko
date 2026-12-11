module gamescript

// The event interpreter currently owns GameWorld.items. Copy it into the menu
// before presenting inventory and before building a save snapshot.
pub fn (mut m ItemManager) sync_from_world(w GameWorld) {
	for id in 0 .. inventory_size {
		m.inventory[id] = w.items[id]
	}
	if m.state != .closed { m.rebuild_display() }
}

pub fn (mut m ItemManager) set_world_item(mut w GameWorld, id int, present bool) bool {
	if !m.set_item(id, present) { return false }
	if present {
		w.items[id] = true
	} else {
		w.items.delete(id)
	}
	return true
}

// Process a supported unlock request from ScriptParser. Other requests must be
// handled by the caller; do not discard them. Drain notices separately.
pub fn (mut m UnlockManager) handle_effect(effect GameEffect) !bool {
	kind := match effect.kind {
		'unlock_profile' { UnlockKind.profile }
		'unlock_wallpaper' { UnlockKind.wallpaper }
		'unlock_theme' { UnlockKind.theme }
		'unlock_achievement' { UnlockKind.achievement }
		else { return false }
	}

	if effect.args.len != 1 { return error('unlock effect requires an id') }
	m.unlock(kind, effect.args[0])
	return true
}
