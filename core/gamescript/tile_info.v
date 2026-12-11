// Source: src/Map/TileInfo.cs
module gamescript

pub struct TileProperty {
pub:
	name  string
	value ?string
	text  string
}

pub struct TileInfo {
pub mut:
	collision   bool
	step_sounds []string
	height      int
}

pub fn (mut t TileInfo) read(properties []TileProperty) ! {
	for p in properties {
		value := p.value or { p.text }
		match p.name.to_lower() {
			'collision' {
				match value.trim_space().to_lower() {
					'true' { t.collision = true }
					'false' { t.collision = false }
					else { return error('invalid collision property: ${value}') }
				}
			}
			'step_sounds' {
				t.step_sounds = value.split('\n')
			}
			else {}
		}
	}
}
