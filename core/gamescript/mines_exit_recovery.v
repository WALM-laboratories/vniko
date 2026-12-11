module gamescript

// Repair the known legacy map208 dismount failure, not arbitrary map positions.
// Event 6 moves right 16 times from (98,15), then down once to (114,16).
// The old deferred ThroughOn could first push Niko down into (114,16),
// making the following move target (114,17), inside the solid lower cliff.
// The saved move target survives later free movement, including at the map edge.
pub fn (mut w GameWorld) recover_mines_exit_position() bool {
	if w.tilemap.map_id != 208 || w.tilemap.wrapping || w.tilemap.size != Vec2{144, 40}
		|| w.flags.is_flag_set(112, w.flag_context) {
		return false
	}
	p := w.player.entity
	if p.graphic.character_name != 'niko_bulb' || p.state.move_route_forcing || p.state.moving
		|| p.state.jumping || p.state.move_target != tile_center(Vec2{114, 17}) {
		return false
	}
	tile := p.current_tile()
	if tile.y < 17 || (w.tilemap.in_bounds(tile) && !w.tilemap.tile_solid(tile)) {
		return false
	}
	safe := Vec2{114, 16}
	if w.tilemap.tile_solid(safe) || !w.passable(p, safe) {
		return false
	}
	w.player.entity.set_tile(safe)
	w.player.entity.old_pos = w.player.entity.state.pos
	w.player.entity.state.collision_direction = 0
	return true
}
