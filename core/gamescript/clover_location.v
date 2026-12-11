// Source: src/TWM/CloverLocation.cs
module gamescript

pub struct CloverLocation {
pub mut:
	id          string
	clover_pos  Vec2 @[json: 'cloverPos']
	draw_offset Vec2 @[json: 'drawOffset']
}
