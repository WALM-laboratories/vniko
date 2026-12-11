module main

import core.gamescript

fn test_map_cache_isolates_runtime_state() {
	mut tilemap := gamescript.new_tile_map(56, gamescript.Vec2{200, 200})!
	tilemap.collision[1] = true
	set := gamescript.TileSet{first_id: 384, anim_frames: 3}
	entry := PreparedGameMap{
		tilemap: tilemap
		sets: [set]
		events: gamescript.MapEvents{events: [gamescript.Event{id: 1, pages: [gamescript.EventPage{through: false}]}]}
	}
	mut cache := PreparedMapCache{}
	cache.put('map56', entry)
	p := cache.get('map56') or { panic('missing cached map') }
	mut runtime := p.runtime_tilemap()
	runtime.collision[1] = false
	runtime.collision[2] = true
	runtime.counters[2] = true
	runtime.terrain[2] = 3
	mut sets := p.runtime_sets()
	sets[0].frame = 2
	mut event := fresh_map_event(p.events.events[0])
	event.pages[0].through = true
	again := cache.get('map56') or { panic('missing cached map') }
	assert again.tilemap.collision[1]
	assert !again.tilemap.collision[2]
	assert !again.tilemap.counters[2]
	assert again.tilemap.terrain[2] == 0
	assert again.sets[0].frame == 0
	assert !again.events.events[0].pages[0].through
}

fn test_map_cache_lru_and_budget() {
	mut cache := PreparedMapCache{}
	for i in 0 .. prepared_map_limit {
		cache.put(i.str(), PreparedGameMap{tilemap: gamescript.new_tile_map(i, gamescript.Vec2{200, 200})!})
	}
	assert cache.order.len == prepared_map_limit
	assert cache.cells == 240000
	cache.get('0') or { panic('missing entry') }
	cache.put('new', PreparedGameMap{tilemap: gamescript.new_tile_map(99, gamescript.Vec2{200, 200})!})
	assert '0' in cache.entries
	assert '1' !in cache.entries
	assert cache.order.len <= prepared_map_limit
	assert cache.cells <= prepared_map_cell_limit
}

fn test_tmx_geometry_xml_retains_non_csv() {
	raw := '<map width="2"><layer><data encoding="csv">1,2</data></layer><objectgroup name="poly_collision"><object><polygon points="0,0 16,0"/></object></objectgroup><layer><data encoding="base64">abc</data></layer></map>'
	assert tmx_geometry_xml(raw) == raw.replace('1,2', '')
}
