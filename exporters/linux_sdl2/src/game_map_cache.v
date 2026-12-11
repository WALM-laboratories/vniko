module main

import core.gamescript
import strings

// Only immutable map resources are cached. No live NPCs, flags, visual state,
// particles, camera, runners or follower state may enter this cache.
struct PreparedGameMap {
	tilemap gamescript.TileMapManager
	sets []gamescript.TileSet
	layers map[int][]gamescript.TileLayer
	events gamescript.MapEvents
	music gamescript.MapMusic
}

const prepared_map_limit = 6
const prepared_map_cell_limit = 250000

struct PreparedMapCache {
mut:
	entries map[string]PreparedGameMap
	order []string // least recently used first
	cells int
}

fn (mut c PreparedMapCache) get(key string) ?PreparedGameMap {
	entry := c.entries[key] or { return none }
	idx := c.order.index(key)
	if idx >= 0 { c.order.delete(idx) }
	c.order << key
	return entry
}

fn (mut c PreparedMapCache) put(key string, entry PreparedGameMap) {
	cells := entry.tilemap.size.x * entry.tilemap.size.y
	if cells <= 0 || cells > prepared_map_cell_limit { return }
	if old := c.entries[key] {
		c.cells -= old.tilemap.size.x * old.tilemap.size.y
		c.entries.delete(key)
		idx := c.order.index(key)
		if idx >= 0 { c.order.delete(idx) }
	}
	for c.order.len >= prepared_map_limit || c.cells + cells > prepared_map_cell_limit {
		old_key := c.order[0]
		old := c.entries[old_key]
		c.cells -= old.tilemap.size.x * old.tilemap.size.y
		c.entries.delete(old_key)
		c.order.delete(0)
	}
	c.entries[key] = entry
	c.order << key
	c.cells += cells
}

fn (p PreparedGameMap) runtime_tilemap() gamescript.TileMapManager {
	// Pools and static event collision mutate the live arrays. Every visit
	// starts from the pristine TMX geometry, never a previous visit's state.
	return gamescript.TileMapManager{
		...p.tilemap
		collision: p.tilemap.collision.clone()
		counters: p.tilemap.counters.clone()
		terrain: p.tilemap.terrain.clone()
	}
}

fn (p PreparedGameMap) runtime_sets() []gamescript.TileSet {
	// The animation timer/frame is mutable; atlas metadata is read-only.
	return p.sets.clone()
}

fn fresh_map_event(event gamescript.Event) gamescript.Event {
	// Entity initialization may modify page.through or page graphics.
	return gamescript.Event{...event, pages: event.pages.clone()}
}

// The CSV has already been parsed by core.parse_tmx_raw. The XML reader
// only needs map attributes and objectgroup geometry. Avoid building a
// second huge text node for each layer. Preserve every non-CSV element.
fn tmx_geometry_xml(raw string) string {
	mut out := strings.new_builder(4096)
	mut cursor := 0
	for {
		start := raw.index_after('<data ', cursor) or { break }
		head := raw.index_after('>', start) or { return raw }
		end := raw.index_after('</data>', head + 1) or { return raw }
		if raw[start..head].contains('encoding="csv"') {
			out.write_string(raw[cursor..head + 1])
			cursor = end
		} else {
			out.write_string(raw[cursor..end])
			cursor = end
		}
	}
	out.write_string(raw[cursor..])
	return out.str()
}
