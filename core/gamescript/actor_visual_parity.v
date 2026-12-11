module gamescript

// Entity.SetNPCSheet resolves the Niko sheet before testing the en prefix.
pub fn actor_sheet(name string, entity_niko bool) string {
	sheet := name.to_lower()
	return if entity_niko && sheet.starts_with('niko') { 'en' + sheet['niko'.len..] } else { sheet }
}

pub fn (mut e Entity) tick_character_aberration(entity_niko bool, mut random RandomSource) {
	if actor_sheet(e.graphic.character_name, entity_niko).starts_with('en') {
		e.character_aberration.tick(mut random)
	}
}

// TileMapManager.DrawEntity renders the same entity at three camera positions.
// No additional entity, collision or script is created.
pub fn entity_draw_cameras(m TileMapManager) []Vec2 {
	if !m.wrapping || m.size.x <= 0 || m.tile_size.x <= 0 { return [m.camera] }
	offset := Vec2{m.size.x * m.tile_size.x, 0}
	return [m.camera, m.camera - offset, m.camera + offset]
}

// Visual-only adjustment for the wide lens crate in the Lamplighter's room.
// Its 16x16 collision box is narrower than the visible sprite. When Niko is
// alongside it, a small Y difference must not put the crate over Niko's body.
// Leave real front/back occlusion, doors sharing red_elevator and all other
// entities on the original GetPixelBottom path.
pub fn crate_adjusted_draw_bottom(actor Entity, player Entity, m TileMapManager) int {
	bottom := actor.draw_bottom(m)
	if m.map_id != 99 || actor.event.name != 'lenses' || actor.graphic.character_name.to_lower() != 'red_elevator'
		|| actor.graphic.tile_id > 384 || actor.always_on_top || actor.always_on_bottom
		|| actor.state.ignore_npc_collision || !player.state.active || player.graphic.opacity <= 0 {
		return bottom
	}
	dx := i64(player.state.pos.x) - actor.state.pos.x
	dy := i64(player.state.pos.y) - actor.state.pos.y
	// A side approach: adjacent but not inside the physical collision box.
	if dx >= -32 * entity_pixel_scale && dx <= 32 * entity_pixel_scale
		&& (dx <= -16 * entity_pixel_scale || dx >= 16 * entity_pixel_scale)
		&& dy >= -4 * entity_pixel_scale && dy <= 4 * entity_pixel_scale {
		player_bottom := player.draw_bottom(m)
		// The renderer sorts the map events before Niko when depths are equal.
		if player_bottom < bottom && player_bottom > -2147483648 {
			return player_bottom
		}
	}
	return bottom
}
