// Source: src/Map/Panorama.cs
module gamescript

pub enum PanoramaType {
	normal
	clamped
	animated_water
	scroll
}
pub struct Panorama {
pub mut:
	name      string
	size      Vec2
	kind      PanoramaType
	back      string
	front     string
	alpha     int
	frame     int
	clamped_x bool
	clamped_y bool
	offset_y  int
	scroll    Vec2
}

pub fn new_panorama(name string, size Vec2) !Panorama {
	if size.x <= 0 || size.y <= 0 { return error('invalid panorama size') }
	mut p := Panorama{
		name: name
		size: size
	}
	suffix := name.all_after_first('/').to_lower()
	match suffix {
		'red', 'red_distort' {
			p.kind = .clamped
		}
		'codebg' {
			p.kind = .scroll
		}
		'green_water', 'dark_water' {
			p.kind = .animated_water
			p.back = name + '3'
			p.front = name + '1'
		}
		'skyline' {
			p.offset_y = 32
		}
		else {}
	}

	return p
}

pub fn (mut p Panorama) tick() {
	match p.kind {
		.animated_water {
			p.alpha += 3
			if p.alpha > 255 {
				p.alpha %= 255
				p.frame = (p.frame + 1) % 3
				p.back = p.front
				p.front = p.name + '${p.frame + 1}'
			}
		}
		.scroll {
			p.scroll.x = (p.scroll.x + 1) % (p.size.x * 4)
			p.scroll.y = (p.scroll.y + 1) % (p.size.y * 4)
		}
		else {}
	}
}

pub fn (p Panorama) save() PanoramaSaveData {
	return PanoramaSaveData{
		name: p.name
		size: p.size
	}
}

pub fn (p Panorama) draw_layers(cam Vec2, player Vec2, map_size Vec2, tile_size Vec2, tone GameTone) ![]TiledDraw {
	mut off := Vec2{}
	match p.kind {
		.scroll {
			off = Vec2{-p.scroll.x / 4 - cam.x, -p.scroll.y / 4 - cam.y}
			off.x %= p.size.x
			off.y %= p.size.y
		}
		.clamped {
			if map_size.x * tile_size.x == 0 || map_size.y * tile_size.y == 0 {
				return error('invalid map dimensions')
			}
			off =
				Vec2{-(player.x * (p.size.x - 320)) / (map_size.x * tile_size.x), -(player.y * (p.size.y - 240)) / (map_size.y * tile_size.y)}
		}
		.normal {
			off = Vec2{(-cam.x / 2) % p.size.x, (-cam.y / 2 + p.offset_y) % p.size.y}
		}
		.animated_water {
			off = Vec2{-cam.x % p.size.x, -cam.y % p.size.y}
		}
	}

	if p.kind != .scroll {
		if off.x > 0 { off.x -= p.size.x }
		if off.y > 0 { off.y -= p.size.y }
	}
	src := Rect{0, 0, p.size.x, p.size.y}
	if p.kind == .animated_water { return [
			TiledDraw{
				asset:  p.back
				offset: off
				source: src
				tone:   tone
			},
			TiledDraw{
				asset:   p.front
				offset:  off
				source:  src
				tone:    tone
				opacity: f32(p.alpha) / 255
			},
		] }
	return [TiledDraw{ asset: p.name, offset: off, source: src, tone: tone }]
}
