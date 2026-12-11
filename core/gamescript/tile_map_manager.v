module gamescript

import math

pub struct TileMapManager {
pub mut:
	map_id                int
	size                  Vec2
	tile_size             Vec2 = Vec2{16, 16}
	collision             []bool
	map_lines             []MapLine
	line_hash             map[int][]int
	counters              []bool
	terrain               []u8
	tileset               TilesetInfoJson
	override_steps        ?[][]string
	camera                Vec2
	old_camera            Vec2
	scroll                Vec2
	shake_offset          f32
	visual                MapVisualState
	background            string
	ambient               GameTone
	wrapping              bool
	correct_ram_positions []Vec2 = [Vec2{80, 59}, Vec2{79, 63}, Vec2{80, 65}, Vec2{83, 59}, Vec2{85, 61}]
}

pub fn new_tile_map(id int, size Vec2) !TileMapManager {
	if size.x <= 0 || size.y <= 0 || i64(size.x) * size.y > 10000000 {
		return error('invalid map size')
	}
	n := size.x * size.y
	return TileMapManager{
		map_id:    id
		size:      size
		collision: []bool{len: n}
		counters:  []bool{len: n}
		terrain:   []u8{len: n}
	}
}

fn (m TileMapManager) in_bounds(p Vec2) bool {
	return p.x >= 0 && p.y >= 0 && p.x < m.size.x && p.y < m.size.y
}

pub fn (m TileMapManager) tile_solid(p Vec2) bool {
	return m.in_bounds(p) && (m.collision[p.x + p.y * m.size.x] or { false })
}

pub fn (m TileMapManager) tile_counter(p Vec2) bool {
	return m.in_bounds(p) && (m.counters[p.x + p.y * m.size.x] or { false })
}

pub fn (mut m TileMapManager) set_solid(p Vec2) {
	if m.in_bounds(p) && p.x + p.y * m.size.x < m.collision.len {
		m.collision[p.x + p.y * m.size.x] = true
	}
}

pub fn (m TileMapManager) tile_id_solid(id int) bool {
	return id >= 0 && ((m.tileset.passages[id] or { u8(0) }) & 15) == 15
}

pub fn (m TileMapManager) tile_priority(id int) u8 {
	return m.tileset.priorities[id] or { u8(0) }
}

pub struct StepSound {
pub:
	names  []string
	volume f32 = 1
}

pub fn (m TileMapManager) step_sound(pixel Vec2) StepSound {
	p := Vec2{pixel.x / m.tile_size.x, pixel.y / m.tile_size.y}
	if !m.in_bounds(p) { return StepSound{} }
	t := int(m.terrain[p.x + p.y * m.size.x] or { u8(0) }) - 1
	if t < 0 { return StepSound{} }
	if steps := m.override_steps { return StepSound{
			names: steps[t] or { []string{} }
		} }
	return StepSound{
		names:  m.tileset.step_sounds[t] or { []string{} }
		volume: m.tileset.step_volumes[t] or { f32(1) }
	}
}

pub fn (m TileMapManager) max_camera() Vec2 {
	return Vec2{math.max(0, m.size.x * m.tile_size.x - 320), math.max(0,
		m.size.y * m.tile_size.y - 240)}
}

pub fn (mut m TileMapManager) update_camera(focus Vec2, locked bool, clamp_to_map bool) {
	m.old_camera = m.camera
	if locked { return }
	m.camera = focus - Vec2{160, 120} + m.scroll.div(256) +
		Vec2{int(math.round(m.shake_offset)) / 2, 0}
	if clamp_to_map {
		limit := m.max_camera()
		m.camera = Vec2{clamp_int(m.camera.x, 0, limit.x), clamp_int(m.camera.y, 0, limit.y)}
	}
}

pub fn (m TileMapManager) keep_on_map(mut e Entity) {
	limit := m.size * m.tile_size.scale(256)
	if e.state.pos.x < 0 || e.state.pos.x > limit.x {
		e.state.pos.x = clamp_int(e.state.pos.x, 0, limit.x)
		e.state.vel.x = 0
	}
	if e.state.pos.y < 0 || e.state.pos.y > limit.y {
		e.state.pos.y = clamp_int(e.state.pos.y, 0, limit.y)
		e.state.vel.y = 0
	}
}

pub struct GameEffect {
pub:
	kind      string
	code      int
	args      []string
	entity_id int
	audio     ?AudioFile
	route     ?MoveRoute
}

pub struct GameWorld {
pub mut:
	flags                  FlagManager = new_flag_manager(false)
	flag_context           FlagContext
	variables              VariableManager = new_variable_manager(false)
	self_switches          SelfSwitchManager
	map_file               string
	smooth_scale_window    bool
	tilemap                TileMapManager
	entities               map[int]Entity
	player                 Player
	items                  map[int]bool
	followers              []int
	follower_manager       FollowerManager
	footprints             []Footprint
	footsplashes           []Footsplash
	common_events          map[int]CommonEvent
	effects                []GameEffect
	fast_travel            FastTravelManager
	filesystem             TWMFilesystem
	wallpaper_override     ?WallpaperInfoSaveData
	film                   FilmPuzzleManager
	brute_force_start      ?i64
	frame_count            i64
	main_triggering_entity_id int = -1
	plight_elapsed_minutes int
}

pub fn (w GameWorld) player_tile() Vec2 {
	return w.player.entity.current_tile()
}

// Original Entity.Passable tests a 16x16 box at the target tile center,
// not equality of tile coordinates (important for wide minecarts and offsets).
pub fn (w GameWorld) passable(e Entity, tile Vec2) bool {
	if !e.state.ignore_map_collision && w.tilemap.tile_solid(tile) { return false }
	if !e.state.ignore_npc_collision {
		center := tile_center(tile)
		probe := Rect{center.x - 2048, center.y - 2048, 4096, 4096}
		for id, other in w.entities {
			if id != e.state.id && !other.never_hash && other.state.active && !other.state.ignore_npc_collision
				&& probe.overlaps_collision(other.collision_rect()) { return false }
		}
		player := w.player.entity
		if e.state.id != player.state.id && !player.state.ignore_npc_collision
			&& probe.overlaps_collision(player.collision_rect()) { return false }
	}
	return true
}

// A diagonal is legal only if one of the two orthogonal paths is clear.
pub fn (w GameWorld) diagonal_passable(e Entity, delta Vec2) bool {
	start := e.current_tile()
	return w.passable(e, start + delta) && (w.passable(e, start + Vec2{delta.x, 0})
		|| w.passable(e, start + Vec2{0, delta.y}))
}

pub fn (w GameWorld) ram_puzzle_check() bool {
	for _, e in w.entities {
		if e.event.name.starts_with('sokoram ')
			&& !w.tilemap.correct_ram_positions.any(it.equals(e.current_tile())) {
			return false
		}
	}
	return true
}

pub fn (mut w GameWorld) pixel_puzzle_reset() {
	for id, e in w.entities {
		if e.event.name.starts_with('pixel ') {
			w.self_switches.unset_self_switch(w.map_file, id, 'A')
		}
	}
}

pub fn (w GameWorld) pixel_puzzle_check(solution []u8, start Vec2, size Vec2) !bool {
	if size.x < 0 || size.y < 0 || i64(size.x) * size.y != solution.len {
		return error('invalid pixel puzzle dimensions')
	}
	for id, e in w.entities {
		if e.event.name.starts_with('pixel ') {
			p := e.current_tile() - start
			if p.x >= 0 && p.y >= 0 && p.x < size.x && p.y < size.y {
				if (solution[p.x + p.y * size.x] != 0) != w.self_switches.is_self_switch_set(w.map_file,
					id, 'A') {
					return false
				}
			}
		}
	}
	return true
}

pub fn (mut w GameWorld) set_flag(id int, value bool) {
	if value {
		w.flags.set_flag(id)
	} else {
		w.flags.unset_flag(id)
	}
}

pub fn (w GameWorld) get_entity(id int, triggering int) !Entity {
	if id == -1 { return w.player.entity }
	key := if id == 0 { triggering } else { id }
	return w.entities[key] or { return error('unknown entity ${key}') }
}

pub fn (mut w GameWorld) store_entity(id int, triggering int, e Entity) {
	if id == -1 {
		w.player.entity = e
	} else {
		key := if id == 0 { triggering } else { id }
		w.entities[key] = e
	}
}
