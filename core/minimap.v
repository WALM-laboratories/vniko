module core

import x.json2

pub struct MinimapPoint {
	x int @[json: 'X']
	y int @[json: 'Y']
}

pub struct MinimapInfoEntry {
	map_id string        @[json: 'MapId']
	offset MinimapPoint  @[json: 'Offset']
	image  string        @[json: 'Image']
	warp   ?MinimapPoint @[json: 'WarpPoint']
}

struct MinimapInfoFile {
	zones map[string][]MinimapInfoEntry
}

pub struct MinimapNode {
	id        string
	direction string
}

struct MinimapNodesFile {
	zones map[string]map[string][]MinimapNode
}

pub struct MinimapEntry {
pub:
	zone     string
	map_id   string
	offset_x int
	offset_y int
	image    string
	has_warp bool
	warp_x   int
	warp_y   int
}

pub struct MinimapLink {
pub:
	zone      string
	map_id    string
	neigh_id  string
	direction string
}

// minimap_zone_keys returns zone names from the minimap info text.
pub fn minimap_zone_keys(text string) []string {
	info := json2.decode[MinimapInfoFile](text) or { return [] }
	return info.zones.keys()
}

// minimap_entries_from_json reads each entry's own coordinates and optional warp.
pub fn minimap_entries_from_json(text string) []MinimapEntry {
	info := json2.decode[MinimapInfoFile](text) or { return [] }
	mut entries := []MinimapEntry{}
	for zone, zone_entries in info.zones {
		for entry in zone_entries {
			warp := entry.warp or { MinimapPoint{} }
			entries << MinimapEntry{
				zone:     zone
				map_id:   entry.map_id
				offset_x: entry.offset.x
				offset_y: entry.offset.y
				image:    entry.image
				has_warp: entry.warp != none
				warp_x:   warp.x
				warp_y:   warp.y
			}
		}
	}
	return entries
}

// minimap_links_from_json reads directed links and preserves their source map and zone.
pub fn minimap_links_from_json(text string) []MinimapLink {
	nodes := json2.decode[MinimapNodesFile](jsonutil_strip_trailing_commas(text)) or { return [] }
	mut links := []MinimapLink{}
	for zone, maps in nodes.zones {
		for map_id, neighbors in maps {
			for node in neighbors {
				links << MinimapLink{
					zone:      zone
					map_id:    map_id
					neigh_id:  node.id
					direction: node.direction
				}
			}
		}
	}
	return links
}

// minimap_image_sample returns up to n distinct, nonempty image names.
pub fn minimap_image_sample(entries []MinimapEntry, n int) string {
	mut names := []string{}
	for entry in entries {
		if names.len >= n {
			break
		}
		if entry.image != '' && entry.image !in names {
			names << entry.image
		}
	}
	return names.join(',')
}

// minimap_warps_present counts entries with an explicit warp point.
pub fn minimap_warps_present(entries []MinimapEntry) int {
	return entries.filter(it.has_warp).len
}

// minimap_entry_count returns the number of map entries.
pub fn minimap_entry_count(entries []MinimapEntry) int {
	return entries.len
}

// minimap_link_count returns the number of directed links.
pub fn minimap_link_count(links []MinimapLink) int {
	return links.len
}

pub struct MinimapView {
	zones []string
	rooms []MinimapEntry
	links []MinimapLink
pub:
	current_map string
pub mut:
	selected string
mut:
	zone_index int
}

// new_minimap_view opens the current map's zone, or the first zone for unlisted maps.
pub fn new_minimap_view(zones []string, entries []MinimapEntry, links []MinimapLink, current_map string) MinimapView {
	mut view := MinimapView{
		zones:       zones
		rooms:       entries
		links:       links
		current_map: current_map
	}
	for room in entries {
		if room.map_id == current_map && room.map_id != '-1' {
			view.zone_index = zones.index(room.zone)
			if view.zone_index >= 0 {
				view.selected = current_map
				return view
			}
		}
	}
	view.zone_index = 0
	view.select_first()
	return view
}

// zone returns the zone being viewed, or an empty name when no zones exist.
pub fn (view MinimapView) zone() string {
	return view.zones[view.zone_index] or { '' }
}

// entries returns the room and background entries for the displayed zone.
pub fn (view MinimapView) entries() []MinimapEntry {
	zone := view.zone()
	return view.rooms.filter(it.zone == zone)
}

fn (mut view MinimapView) select_first() {
	view.selected = ''
	for room in view.entries() {
		if room.map_id != '-1' && room.map_id != '' {
			view.selected = room.map_id
			break
		}
	}
}

// next_zone cycles the display in asset order without changing the current map.
pub fn (mut view MinimapView) next_zone() {
	if view.zones.len > 0 {
		view.zone_index = (view.zone_index + 1) % view.zones.len
		view.select_first()
	}
}

// move follows a directed edge in the viewed zone if its destination exists.
pub fn (mut view MinimapView) move(direction string) {
	zone := view.zone()
	for link in view.links {
		if link.zone == zone && link.map_id == view.selected && link.direction == direction
			&& view.rooms.any(it.zone == zone && it.map_id == link.neigh_id) {
			view.selected = link.neigh_id
			return
		}
	}
}
