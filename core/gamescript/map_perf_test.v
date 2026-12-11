module gamescript

// TileMapManager.LoadMap derives collision and draw heights from the same
// TMX layers. Take the layers before splitting them by draw height.
fn (mut m TileMapManager) prepare_layers_reference(source []TileLayer, sets []TileSet) !map[int][]TileLayer {
	mut heights := map[int][]TileLayer{}
	heights[0] = source.clone()
	for y in 0 .. m.size.y {
		for x in 0 .. m.size.x {
			index := x + y * m.size.x
			for layer in source {
				id := layer.rpgmaker_tile_id(x, y, sets)!
				passage := m.tileset.passages[id] or {
					return error('missing passage for tile ${id}')
				}
				terrain := m.tileset.terrain_tags[id] or {
					return error('missing terrain for tile ${id}')
				}
				m.counters[index] = m.counters[index] || passage & 128 != 0
				if terrain != 0 {
					m.terrain[index] = terrain
				}
			}
			for i := source.len - 1; i >= 0; i-- {
				id := source[i].rpgmaker_tile_id(x, y, sets)!
				if id >= 48 || source.len - i >= 3 {
					if m.tile_id_solid(id) {
						m.collision[index] = true
						break
					}
					if m.tile_priority(id) == 0 {
						break
					}
				}
			}
		}
	}
	for i, layer in source {
		heights[0][i].tiles = layer.tiles.clone()
		for index, gid in layer.tiles {
			id := layer.rpgmaker_tile_id(index % m.size.x, index / m.size.x, sets)!
			height := int(m.tile_priority(id))
			if height == 0 || gid == 0 {
				continue
			}
			mut layers := heights[height] or { []TileLayer{} }
			mut target := layers.len
			for j, l in layers {
				if l.tiles[index] == 0 {
					target = j
					break
				}
			}
			if target == layers.len {
				layers << new_tile_layer(layer.name, m.size)!
			}
			layers[target].tiles[index] = gid
			heights[height] = layers
			heights[0][i].tiles[index] = 0
		}
	}
	return heights
}

fn test_prepare_layers_cached_matches_reference() {
 size := Vec2{64, 40}
 sets := [new_tile_set(1, 'autotiles/a.tsx', Vec2{16,16}, 48, 8, '../Content/autotiles/a.png', Vec2{128,96})!,
  new_tile_set(49, 'tilesets/b.tsx', Vec2{16,16}, 400, 8, '../Content/tilesets/b.png', Vec2{128,800})!]
 mut layers := []TileLayer{}
 for l in 0 .. 3 {
  mut layer := new_tile_layer('layer${l}', size)!
  for i in 0 .. layer.tiles.len {
   layer.tiles[i] = i16((i * (l + 3) + l * 7) % 78)
  }
  layers << layer
 }
 info := TilesetInfoJson{
  passages: []u8{len: 450, init: u8(if index % 3 == 0 { 143 } else { 0 })}
  terrain_tags: []u8{len: 450, init: u8(index % 4)}
  priorities: []u8{len: 450, init: u8(index % 6)}
 }
 mut before := new_tile_map(1,size)!
 before.tileset = info
 mut after := new_tile_map(1,size)!
 after.tileset = info
 old_layers := before.prepare_layers_reference(layers,sets)!
 new_layers := after.prepare_layers(layers,sets)!
 assert before.collision == after.collision
 assert before.counters == after.counters
 assert before.terrain == after.terrain
 assert old_layers.keys().len == new_layers.keys().len
 for height, expected in old_layers {
  actual := new_layers[height]
  assert expected.len == actual.len
  for i, layer in expected {
   assert layer.name == actual[i].name
   assert layer.tiles == actual[i].tiles
  }
 }
}

fn test_tone_animation_hint() {
 mut visual := MapVisualState{}
 assert !visual.tone_is_animating()
 visual.set_tone(tone_black, 30)
 for _ in 0 .. 30 {
  assert visual.tone_is_animating()
  visual.tick(false)
 }
 assert !visual.tone_is_animating()
 assert visual.screen_tone.equals(tone_black)
}
