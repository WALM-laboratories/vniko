module gamescript

// GID metadata is constant for the entire map, not for each occurrence of a tile.
struct PreparedLayerTile {
	id int
	counter bool
	terrain u8
	solid bool
	priority int
}

// TileMapManager.LoadMap derives collision and draw heights from the same
// TMX layers. Take the layers before splitting them by draw height.
pub fn (mut m TileMapManager) prepare_layers(source []TileLayer, sets []TileSet) !map[int][]TileLayer {
	mut heights := map[int][]TileLayer{}
	heights[0] = source.clone()
	mut metadata := map[i16]PreparedLayerTile{}
	for y in 0 .. m.size.y {
		for x in 0 .. m.size.x {
			index := x + y * m.size.x
			for layer in source {
				gid := layer.tile_id(x, y)!
				info := metadata[gid] or {
					id := int(layer.rpgmaker_tile_id(x, y, sets)!)
					passage := m.tileset.passages[id] or {
						return error('missing passage for tile ${id}')
					}
					terrain := m.tileset.terrain_tags[id] or {
						return error('missing terrain for tile ${id}')
					}
					value := PreparedLayerTile{
						id: id
						counter: passage & 128 != 0
						terrain: terrain
						solid: m.tile_id_solid(id)
						priority: int(m.tile_priority(id))
					}
					metadata[gid] = value
					value
				}
				m.counters[index] = m.counters[index] || info.counter
				if info.terrain != 0 {
					m.terrain[index] = info.terrain
				}
			}
			for i := source.len - 1; i >= 0; i-- {
				gid := source[i].tiles[index]
				info := metadata[gid]
				if info.id >= 48 || source.len - i >= 3 {
					if info.solid {
						m.collision[index] = true
						break
					}
					if info.priority == 0 {
						break
					}
				}
			}
		}
	}
	for i, layer in source {
		heights[0][i].tiles = layer.tiles.clone()
		for index, gid in layer.tiles {
			if gid == 0 { continue }
			height := metadata[gid].priority
			if height == 0 { continue }
			if height !in heights { heights[height] = []TileLayer{} }
			// Mutate the existing bucket rather than copying it for each tile.
			mut target := heights[height].len
			for j, l in heights[height] {
				if l.tiles[index] == 0 {
					target = j
					break
				}
			}
			if target == heights[height].len {
				heights[height] << new_tile_layer(layer.name, m.size)!
			}
			heights[height][target].tiles[index] = gid
			heights[0][i].tiles[index] = 0
		}
	}
	return heights
}
