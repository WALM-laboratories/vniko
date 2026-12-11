module core

fn test_minimap_shipped_data() {
	info := $embed_file('../game/gamedata/oneshot_minimap_info.json').to_string()
	nodes := $embed_file('../game/gamedata/oneshot_minimap_nodes.json').to_string()

	entries := minimap_entries_from_json(info)
	assert entries.len == 48
	assert minimap_warps_present(entries) == 44
	assert minimap_zone_keys(info) == ['Blue', 'Green', 'Red', 'RedGround']
	barrens := entries.filter(it.image == 'barrens_12')[0]
	assert barrens.map_id == '12'
	assert barrens.offset_x == 78
	assert barrens.offset_y == 141
	assert barrens.warp_x == 86
	assert barrens.warp_y == 156
	links := minimap_links_from_json(nodes)
	assert links.len == 82
	assert links.any(it.zone == 'Blue' && it.map_id == '12' && it.neigh_id == '14'
		&& it.direction == 'right')
}

fn test_minimap_browsing_keeps_current_map_separate_from_selection() {
	info := $embed_file('../game/gamedata/oneshot_minimap_info.json').to_string()
	nodes := $embed_file('../game/gamedata/oneshot_minimap_nodes.json').to_string()
	zones := minimap_zone_keys(info)
	entries := minimap_entries_from_json(info)
	links := minimap_links_from_json(nodes)
	mut view := new_minimap_view(zones, entries, links, '12')
	assert view.zone() == 'Blue'
	assert view.selected == '12'
	view.move('right')
	assert view.selected == '14'
	assert view.current_map == '12'
	view.next_zone()
	assert view.zone() == 'Green'
	assert view.selected == '128'
	view.move('not-a-direction')
	assert view.selected == '128'

	view = new_minimap_view(zones, entries, links, '2')
	assert view.zone() == 'Blue'
	assert view.selected == '12'
	assert !view.entries().any(it.map_id == '2')
}
