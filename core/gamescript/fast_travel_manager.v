// Source: src/FastTravelManager.cs. The caller supplies metadata and localization.
module gamescript

@[json_as_number]
pub enum FastTravelZone {
	none = 0
	blue = 1
	green
	red
	red_ground
}

pub struct FastTravelLocation {
pub mut:
	zone      FastTravelZone
	map_id    int  @[json: 'mapId']
	tile_pos  Vec2 @[json: 'tilePos']
	direction Direction
}

pub struct FastTravelSaveData {
pub mut:
	unlocked_locations []FastTravelLocation @[json: 'unlockedLocations']
	unlocked           bool
	current_zone       FastTravelZone @[json: 'currentZone']
}

pub struct FastTravelManager {
pub mut:
	unlocked      bool
	current_zone  FastTravelZone
	zone_names    map[string]string
	minimap_zones MinimapMetadata
	minimap_nodes MinimapNodeData
mut:
	unlocked_fast_travels map[int][]FastTravelLocation
}

pub fn (mut m FastTravelManager) disable_fast_travel() {
	m.unlocked = false
}

pub fn (mut m FastTravelManager) enable_fast_travel() {
	m.unlocked = true
}

fn (mut m FastTravelManager) add_location(location FastTravelLocation) {
	key := int(location.zone)
	mut locations := m.unlocked_fast_travels[key]
	if !locations.any(it.map_id == location.map_id) {
		locations << location
		m.unlocked_fast_travels[key] = locations
	}
}

pub fn (mut m FastTravelManager) unlock_location(location FastTravelLocation) {
	m.add_location(location)
	m.unlocked = true
	m.current_zone = location.zone
}

fn zone_key(zone FastTravelZone) string {
	return match zone {
		.blue { 'Blue' }
		.green { 'Green' }
		.red { 'Red' }
		.red_ground { 'RedGround' }
		.none { '0' }
	}
}

pub fn (m FastTravelManager) current_zone_name() ?string {
	return m.zone_names[zone_key(m.current_zone)]
}

pub fn (m FastTravelManager) current_fast_travels() []FastTravelLocation {
	return m.unlocked_fast_travels[int(m.current_zone)].clone()
}

pub fn (m FastTravelManager) current_minimap() []MinimapInfo {
	return m.minimap_zones.zones[zone_key(m.current_zone)].clone()
}

pub fn (m FastTravelManager) current_minimap_edges() map[string][]MinimapEdge {
	return m.minimap_nodes.zones[zone_key(m.current_zone)].clone()
}

pub fn (m FastTravelManager) get_save_data() FastTravelSaveData {
	mut locations := []FastTravelLocation{}
	for _, value in m.unlocked_fast_travels {
		locations << value
	}
	return FastTravelSaveData{
		unlocked_locations: locations
		unlocked:           m.unlocked
		current_zone:       m.current_zone
	}
}

pub fn (mut m FastTravelManager) load_save_data(data ?FastTravelSaveData) {
	m.unlocked_fast_travels.clear()
	d := data or { return }
	for location in d.unlocked_locations {
		m.add_location(location)
	}
	m.unlocked = d.unlocked
	m.current_zone = d.current_zone
}
