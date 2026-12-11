// Source: Entity.cs HandleSpecialCollision, !bigpool and !smallpool.
module gamescript

pub fn (mut m TileMapManager) add_pool_collision(actor Entity) {
	name := actor.event.name.to_lower()
	tile := actor.current_tile()
	if name == '!bigpool' {
		for x in -4 .. 5 {
			m.set_solid(tile + Vec2{x, -7})
		}
		for y in -6 .. -3 {
			m.set_solid(tile + Vec2{-5, y})
			m.set_solid(tile + Vec2{5, y})
		}
		for x in [-4, -3, 3, 4] {
			m.set_solid(tile + Vec2{x, -3})
		}
		for x in -2 .. 3 {
			m.set_solid(tile + Vec2{x, -2})
		}
	} else if name == '!smallpool' {
		for y in -1 .. 1 {
			for x in -1 .. 2 {
				m.set_solid(tile + Vec2{x, y})
			}
		}
	}
}

// Entity.Initialize converts these unconditional animated water/sparkle
// entities into through sprites, but keeps their original solid tile.
pub fn (mut m TileMapManager) register_water_sprite(mut actor Entity) {
	if actor.event.pages.len != 1 { return }
	page := actor.event.pages[0]
	c := page.condition
	if c.self_switch_valid || c.switch1_valid || c.switch2_valid || c.variable_valid { return }
	if page.graphic.character_name.to_lower() !in ['sparkle_blue1', 'sparkle_blue2',
		'water_waves_blue', 'water_waves_blue2', 'water_waves_blue_wide'] { return }
	if !actor.state.ignore_npc_collision { m.set_solid(actor.current_tile()) }
	actor.state.ignore_npc_collision = true
	actor.state.ignore_map_collision = true
	actor.event.pages[0].through = true
}

// Entity.HandleSpecialCollision: the visible original is through; its invisible
// children retain the page conditions, original collision and interaction list.
// IDs are allocated after max(map event ID), in original event/offset order.
pub fn special_collision_offsets(name string) []Vec2 {
	return match name.to_lower() {
		'!specialpool' { [Vec2{-1, 0}, Vec2{0, 0}, Vec2{1, 0}, Vec2{-1, -1}, Vec2{0, -1}, Vec2{1, -1}] }
		'!vendor' { [Vec2{-1, 0}, Vec2{0, 0}, Vec2{1, 0}] }
		'!glitch', '!bed', '!lens' { [Vec2{0, 0}, Vec2{0, -1}] }
		else { []Vec2{} }
	}
}

pub fn has_special_collision_layout(name string) bool {
	return name.to_lower() in ['!bigpool', '!smallpool', '!specialpool', '!vendor', '!glitch', '!bed', '!lens']
}

pub fn (mut actor Entity) make_special_collision_children(mut next_id CollisionEntityIds) []Entity {
	mut children := []Entity{}
	for offset in special_collision_offsets(actor.event.name) {
		next_id.last++
		mut pages := actor.event.pages.clone()
		for mut page in pages {
			page.move_type = 0
			page.always_on_bottom = false
			page.graphic = EventGraphic{opacity: 255}
		}
		mut child := new_entity(Event{
			id: next_id.last
			name: actor.event.name + '_clone'
			x: actor.event.x
			y: actor.event.y
			pages: pages
		})
		child.special_collision_parent = actor.state.id
		child.state.pos = tile_center(Vec2{actor.event.x, actor.event.y} + offset)
		child.old_pos = child.state.pos
		children << child
	}
	if has_special_collision_layout(actor.event.name) {
		actor.event.pages = actor.event.pages.clone()
		for mut page in actor.event.pages { page.through = true }
		actor.state.ignore_map_collision = true
		actor.state.ignore_npc_collision = true
	}
	return children
}

pub struct CollisionEntityIds {
pub mut:
	last int = 10
}

pub fn collision_entity_ids(events []Event) CollisionEntityIds {
	mut result := CollisionEntityIds{}
	if events.len > 0 { result.last = events[0].id }
	for event in events {
		if event.id > result.last { result.last = event.id }
	}
	return result
}

// Entity.Initialize: an unconditional, non-interactive entity that never moves
// is represented by a map tile, not a dynamically colliding NPC. Keep its
// event/animation alive; NeverHash only excludes it from collision queries.
pub fn (mut m TileMapManager) register_static_collision(mut actor Entity) {
	if actor.event.pages.len != 1 { return }
	page := actor.event.pages[0]
	c := page.condition
	if c.self_switch_valid || c.switch1_valid || c.switch2_valid || c.variable_valid { return }
	if page.trigger !in [3, 4] && page.list.len > 1 { return }
	if page.move_type in [1, 2] { return }
	if page.move_type == 3 {
		if route := page.move_route {
			for command in route.list {
				if command.code >= 1 && command.code <= 13 { return }
			}
		}
	}
	actor.never_hash = true
	if !actor.state.ignore_npc_collision {
		// Special collision children are initialized at the parent tile in C#
		// before their positional offset is applied.
		tile := if actor.special_collision_parent >= 0 { Vec2{actor.event.x, actor.event.y} } else { actor.current_tile() }
		m.set_solid(tile)
		actor.static_tile_collision = true
		actor.state.ignore_map_collision = true
		actor.state.ignore_npc_collision = true
	}
}
