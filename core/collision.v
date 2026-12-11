module core

import os

// CollisionObject is one <object> inside a TMX <objectgroup> (map-scope
// geometry, not events). x/y are pixel coords (Tiled), w/h optional.
// For map2 there are 0 objects — walls/spawn come from events (Phase 3).
pub struct CollisionObject {
pub:
	id   int
	name string
	x    int
	y    int
	w    int
	h    int
}

// CollisionLayer is one <objectgroup> of a TMX (e.g. "poly_collision").
pub struct CollisionLayer {
pub:
	id   int
	name string
	objs []CollisionObject
}

// parse_collision_layers extracts all <objectgroup> blocks from raw TMX
// text and returns them as CollisionLayers (objects only; polyline/polygon
// points are out of scope for map2 which has 0 objects).
pub fn parse_collision_layers(tmx_raw string) []CollisionLayer {
	mut out := []CollisionLayer{}
	mut rest := tmx_raw
	for {
		start := rest.index('<objectgroup') or { break }
		rest = rest[start..]
		end := rest.index('</objectgroup>') or { break }
		block := rest[..end]
		rest = rest[end..]
		lid := attr_int(block, 'id') or { 0 }
		lname := attr(block, 'name') or { 'layer${lid}' }
		mut objs := []CollisionObject{}
		mut o_rest := block
		for {
			ostart := o_rest.index('<object') or { break }
			o_rest = o_rest[ostart..]
			oend := o_rest.index('>') or { break }
			ohdr := o_rest[..oend]
			oid := attr_int(ohdr, 'id') or { 0 }
			oname := attr(ohdr, 'name') or { '' }
			ox := attr_int(ohdr, 'x') or { 0 }
			oy := attr_int(ohdr, 'y') or { 0 }
			ow := attr_int(ohdr, 'width') or { 0 }
			oh := attr_int(ohdr, 'height') or { 0 }
			objs << CollisionObject{
				id:   oid
				name: oname
				x:    ox
				y:    oy
				w:    ow
				h:    oh
			}
			o_rest = o_rest[oend..]
		}
		out << CollisionLayer{
			id:   lid
			name: lname
			objs: objs
		}
	}
	return out
}

// parse_tmx_collisions is the convenience entry: file path -> layers.
pub fn parse_tmx_collisions(path string) []CollisionLayer {
	raw := os.read_file(path) or { return [] }
	return parse_collision_layers(raw)
}

// event_collisions converts a maps/events_map<ID>.json into one synthetic
// "event_collision" layer: every event whose page-0 `through` is false
// becomes a 16x16 tile rect at event x/y (tile coords -> px). This is how
// map2 gets its walls — map2 has 0 <objectgroup> objects; its solids are
// through=false events (id16 window light 22,14; id5 hat left 14,15;
// id11 remote 23,18 in events_map2.json). Events with no pages or
// through=true are passable and produce no rect. Used by core move() and
// the exporter collision draw pass.
pub fn event_collisions(events_path string) []CollisionLayer {
	evs := load_map_events(events_path) or { return [] }
	mut objs := []CollisionObject{}
	for ev in evs {
		if ev.pages.len > 0 && ev.pages[0].through == false {
			objs << CollisionObject{
				id:   ev.id
				name: ev.name
				x:    ev.x * tile_size
				y:    ev.y * tile_size
				w:    tile_size
				h:    tile_size
			}
		}
	}
	return [CollisionLayer{ id: 0, name: 'event_collision', objs: objs }]
}
