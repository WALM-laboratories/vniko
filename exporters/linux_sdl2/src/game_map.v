module main

import core
import core.gamescript
import encoding.xml
import os
import time

struct LoadedGameMap {
mut:
	sets      []gamescript.TileSet
	layers    map[int][]gamescript.TileLayer
	panorama  ?gamescript.Panorama
	fog ?gamescript.Fog
	particles []gamescript.FireflyParticle
	event_ids []int
	collectible_ids []int
	credits_text map[int]gamescript.CreditsTextEntity
}

fn load_game_tileset(ref core.TilesetRef, tmx_dir string, mut assets GameAssets) !gamescript.TileSet {
	path := os.join_path(tmx_dir, ref.source)
	doc := parse_game_xml(os.read_file(path)!)!
	image := doc.root.get_elements_by_tag('image')[0] or { return error('${path}: no image') }
	source := image.attributes['source']
	texture := assets.load_plain(source.all_after_first('Content/').all_before_last('.png'))!
	attr := doc.root.attributes.clone()
	return gamescript.new_tile_set(ref.firstgid, ref.source, gamescript.Vec2{attr['tilewidth'].int(), attr['tileheight'].int()},
		attr['tilecount'].int(), attr['columns'].int(), source, gamescript.Vec2{texture.w, texture.h})!
}

fn parse_game_xml(raw string) !xml.XMLDocument {
	// The shipped Tiled files allow whitespace around attribute equals
	// signs; V's XML reader expects the quote immediately after '='.
	return xml.XMLDocument.from_string(raw.replace('= "', '="'))
}

fn load_game_map_lines(doc xml.XMLDocument) ![]gamescript.MapLine {
	mut lines := []gamescript.MapLine{}
	for group in doc.get_elements_by_tag('objectgroup') {
		if group.attributes['name'].to_lower() != 'poly_collision' {
			continue
		}
		for obj in group.get_elements_by_tag('object') {
			poly := obj.get_elements_by_tag('polygon')[0] or { continue }
			mut vertices := []gamescript.Vec2{}
			for pair in poly.attributes['points'].split(' ').filter(it != '') {
				parts := pair.split(',')
				if parts.len != 2 {
					return error('invalid polygon point: ${pair}')
				}
				vertices << gamescript.Vec2{int(obj.attributes['x'].f64() + parts[0].f64()) * 256, int(
					obj.attributes['y'].f64() + parts[1].f64()) * 256}
			}
			for i, vertex in vertices {
				lines << gamescript.new_map_line(vertex, vertices[(i + 1) % vertices.len],
					lines.len)!
			}
		}
	}
	return lines
}

fn (s GameSession) prepare_game_map(id int, mut host WmeBootHost) !PreparedGameMap {
	trace := os.getenv('ONESHOT_PERF_TRACE') == '1'
	watch := time.new_stopwatch()
	map_file := 'map${id}'
	path := os.join_path(host.wd, 'game/gamedata/maps', map_file + '.tmx')
	raw := os.read_file(path)!
	tmx := core.parse_tmx_raw(raw)!
	doc := parse_game_xml(tmx_geometry_xml(raw))!
	parse_ms := watch.elapsed().microseconds()
	size := gamescript.Vec2{tmx.w, tmx.h}
	mut tilemap := gamescript.new_tile_map(id, size)!
	tilemap.tile_size =
		gamescript.Vec2{doc.root.attributes['tilewidth'].int(), doc.root.attributes['tileheight'].int()}
	tilemap.tileset = s.tilesets[tmx.tileset_id] or {
		return error('${map_file}: missing tileset metadata ${tmx.tileset_id}')
	}
	mut sets := []gamescript.TileSet{}
	for ref in tmx.tilesets {
		sets << load_game_tileset(ref, os.dir(path), mut host.assets)!
	}
	textures_ms := watch.elapsed().microseconds()
	mut layers := []gamescript.TileLayer{cap: tmx.layers.len}
	for layer in tmx.layers {
		mut game_layer := gamescript.new_tile_layer(layer.name, size)!
		for row, tiles in layer.data {
			for col, gid in tiles {
				if gid < 0 || gid > 32767 {
					return error('${map_file}: unsupported GID ${gid}')
				}
				game_layer.tiles[row * size.x + col] = i16(gid)
			}
		}
		layers << game_layer
	}
	prepared_layers := tilemap.prepare_layers(layers, sets)!
	tilemap.set_collision_lines(load_game_map_lines(doc)!)!
	geometry_ms := watch.elapsed().microseconds()
	events := core.read_map_events(os.join_path(os.dir(path), 'events_${map_file}.json'))!
	music := read_game_data[gamescript.MapMusic](host.wd, 'maps/music_${map_file}.json')!
	if trace {
		total := watch.elapsed().microseconds()
		eprintln('map_prepare map=${id} total_ms=${f64(total)/1000:.2f} parse_ms=${f64(parse_ms)/1000:.2f} tilesets_ms=${f64(textures_ms-parse_ms)/1000:.2f} geometry_ms=${f64(geometry_ms-textures_ms)/1000:.2f} event_data_ms=${f64(total-geometry_ms)/1000:.2f}')
	}
	return PreparedGameMap{tilemap: tilemap, sets: sets, layers: prepared_layers, events: events, music: music}
}

fn (mut s GameSession) load_map(id int, x f32, y f32, direction gamescript.Direction, mut host WmeBootHost) ! {
	trace := os.getenv('ONESHOT_PERF_TRACE') == '1'
	watch := time.new_stopwatch()
	map_file := 'map${id}'
	key := '${host.wd}|${host.assets.language}|${id}'
	mut cache_hit := true
	prepared := s.map_cache.get(key) or {
		cache_hit = false
		entry := s.prepare_game_map(id, mut host)!
		s.map_cache.put(key, entry)
		entry
	}
	mut tilemap := prepared.runtime_tilemap()
	mut loaded := LoadedGameMap{sets: prepared.runtime_sets(), layers: prepared.layers}
	if tilemap.tileset.panorama_name != '' {
		loaded.panorama = load_game_panorama(tilemap.tileset.panorama_name, mut host.assets)!
	}
	events := prepared.events
	music := prepared.music
	catalog := s.locale.map_file(id)
	s.locale.load_catalog(catalog, read_optional_game_file(os.join_path(host.wd, 'game/gamedata',
		catalog.path))!)!

	data_ms := watch.elapsed().microseconds()
	s.world.map_file = map_file
	tilemap.visual = s.world.tilemap.visual
	tilemap.shake_offset = s.world.tilemap.shake_offset
	s.world.tilemap = tilemap
	s.bubbles.clear()
	s.world.footprints.clear()
	s.world.footsplashes.clear()
	s.world.player.footprint_timer = 0
	s.world.entities.clear()
	s.parallel = gamescript.keep_global_parallel_runners(s.parallel)
	mut collision_ids := gamescript.collision_entity_ids(events.events)
	for template in events.events {
		event := fresh_map_event(template)
		if event.name in ['@text', '@text_small'] {
			credits := gamescript.load_credits_text_entity(event, s.world)!
			// Blank/inactive credits are killed on the first C# update.
			if credits.kill_after_update { continue }
			loaded.credits_text[event.id] = credits
			s.world.entities[event.id] = credits.entity
			loaded.event_ids << event.id
			continue
		}
		mut entity := gamescript.new_entity(event)
		entity.spawned_on_collision = s.world.tilemap.tile_solid(gamescript.Vec2{event.x, event.y})
		// Entity.Initialize checks spawn collision before adding its special pool geometry.
		s.world.tilemap.add_pool_collision(entity)
		mut children := entity.make_special_collision_children(mut collision_ids)
		for mut child in children {
			child.spawned_on_collision = s.world.tilemap.tile_solid(gamescript.Vec2{event.x, event.y})
			child.refresh_page(s.world)!
			s.world.tilemap.register_static_collision(mut child)
			s.world.entities[child.state.id] = child
			loaded.event_ids << child.state.id
		}
		entity.refresh_page(s.world)!
		s.world.tilemap.register_water_sprite(mut entity)
		s.world.tilemap.register_static_collision(mut entity)
		s.world.entities[event.id] = entity
		loaded.event_ids << event.id
		if entity.is_collectible() { loaded.collectible_ids << event.id }
	}
	px := (x + 0.5) * tilemap.tile_size.x
	py := (y + 0.5) * tilemap.tile_size.y
	if s.world.player.entity.state.id == 0 {
		s.world.player = gamescript.new_player(999999, px, py)
		s.world.player.entity.state.direction = .down
	} else {
		s.world.player.map_changed(999999, px, py)
	}
	if direction != .none {
		s.world.player.entity.state.direction = direction
	}
	s.loaded = loaded
	s.world.spawn_followers()!
	s.update_camera()
	s.particle_previous_camera = s.world.tilemap.camera
	entities_ms := watch.elapsed().microseconds()
	if music.autoplay_bgm {
		if bgm := music.bgm {
			host.play_song(bgm.name, bgm.volume, bgm.pitch)!
		}
	}
	if trace {
		total := watch.elapsed().microseconds()
		eprintln('map_load map=${id} total_ms=${f64(total)/1000:.2f} cache_hit=${cache_hit} prepare_and_locale_ms=${f64(data_ms)/1000:.2f} entities_ms=${f64(entities_ms-data_ms)/1000:.2f} audio_ms=${f64(total-entities_ms)/1000:.2f}')
	}
	println('game: map=${id} spawn=${x},${y} direction=${s.world.player.entity.state.direction} events=${events.events.len}')
}

fn load_game_panorama(name string, mut assets GameAssets) !gamescript.Panorama {
	asset := 'panoramas/${name}'
	tex := assets.load_plain(asset)!
	return gamescript.new_panorama(asset, gamescript.Vec2{tex.w, tex.h})!
}

fn (mut s GameSession) update_camera() {
	flags := s.world.flags
	ctx := s.world.flag_context
	s.world.tilemap.update_camera(s.world.player.entity.pixel_pos(), flags.is_flag_set(100, ctx), flags.is_flag_set(98,
		ctx))
}

// TileMapManager.SpawnFireflyParticles: replace the set with 30 particles.
fn (mut s GameSession) spawn_fireflies(mut assets GameAssets) ! {
 tex := assets.load(gamescript.firefly_sprite_name)!
 mut particles := []gamescript.FireflyParticle{cap: 30}
 for _ in 0 .. 30 { particles << gamescript.new_firefly_particle(gamescript.Vec2{tex.w, tex.h}, mut s.rng)! }
 s.loaded.particles = particles
}
