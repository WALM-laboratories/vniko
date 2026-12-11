module core

import os
import x.json2
import core.gamescript

// EventCommand is one entry in the original event page command list.
pub type EventCommand = gamescript.EventCommand

pub type EventGraphic = gamescript.EventGraphic
pub type EventCondition = gamescript.EventCondition
pub type MoveRouteCommand = gamescript.MoveCommand
pub type MoveRoute = gamescript.MoveRoute
pub type EventPage = gamescript.EventPage
pub type MapEvent = gamescript.Event

// MapEventsFile is the oneshot maps/events_map<ID>.json envelope.
pub type MapEventsFile = gamescript.MapEvents

// load_map_events reads maps/events_map<ID>.json and returns its events.
pub fn load_map_events(path string) ![]MapEvent {
	events := read_map_events(path)!
	return events.events.map(MapEvent(it))
}

pub fn read_map_events(path string) !gamescript.MapEvents {
	raw := os.read_file(path) or { return error('events read ${path}: ${err}') }
	return json2.decode[gamescript.MapEvents](jsonutil_strip_trailing_commas(raw)) or {
		return error('events decode ${path}: ${err}')
	}
}

// EventSprite is the spawn source for an event page that displays a
// character graphic (Niko). tile_id==0 means character_name carries the
// sprite; tile_id>0 means a tile from the map tileset (window light).
pub struct EventSprite {
pub:
	id             int
	name           string
	x              int
	y              int
	page           int
	character_name string
	character_hue  int
	tile_id        int
	direction      int
	pattern        int
	trigger        int
	through        bool
	// has_sprite is true when the page graphic carries a character_name
	// (the real Niko sprite). character_name is empty in the shipped
	// map2 data (all 20 events) so the spawn draws the atlas tile cell
	// instead — honest fallback, the real sprite waits for Phase 4 /
	// asset import (imports character_name pngs from gamedata). The flag
	// is headless-visible so step 3.3 proves it reads the field, not a
	// constant.
	has_sprite bool
}

// event_sprites extracts spawn candidates from a map's events file.
// Only pages with a graphic (character_name != '' or tile_id > 0) are
// returned; the first such page wins per event (page 0 = default).
// For map2: id16 "window light" at tile 22,14 — verified by the probe.
pub fn event_sprites(events_path string) []EventSprite {
	mef := read_map_events(events_path) or { return [] }
	mut out := []EventSprite{}
	for ev in mef.events {
		if ev.pages.len == 0 {
			continue
		}
		// pick the first page that has a graphic
		mut chosen := -1
		for i, p in ev.pages {
			if p.graphic.character_name != '' || p.graphic.tile_id > 0 {
				chosen = i
				break
			}
		}
		if chosen < 0 {
			continue
		}
		pg := ev.pages[chosen]
		out << EventSprite{
			id:             ev.id
			name:           ev.name
			x:              ev.x
			y:              ev.y
			page:           chosen
			character_name: pg.graphic.character_name
			character_hue:  pg.graphic.character_hue
			tile_id:        pg.graphic.tile_id
			direction:      pg.graphic.direction
			pattern:        pg.graphic.pattern
			trigger:        pg.trigger
			through:        pg.through
			has_sprite:     pg.graphic.character_name != ''
		}
	}
	return out
}

// niko_spawn returns the first event whose page-0 graphic carries a
// character_name (the real Niko sprite). Falls back to the first event
// with any graphic (tile_id>0) so map2 (no character_name in the shipped
// gamedata) still gets a spawn source for the camera focus. The focus
// uses the event x/y (map2: id16 window light tile 22,14), NOT the
// tile_id — tile_id only selects which atlas cell to draw.
pub fn niko_spawn(events_path string) ?EventSprite {
	sp := event_sprites(events_path)
	if sp.len == 0 {
		return none
	}
	// real Niko sprite first (character_name set)
	for s in sp {
		if s.character_name != '' {
			return s
		}
	}
	// shipped map2 has no character_name — first graphic event wins;
	// the renderer uses x/y as the camera focus, tile_id as the cell.
	return sp[0]
}
