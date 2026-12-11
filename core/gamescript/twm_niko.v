// Source: src/TWM/TWMNiko.cs
module gamescript

pub struct TWMNiko {
pub mut:
	pos         Vec2
	frame       int
	timer       int
	moved       bool
	solstice    bool
	entity_niko bool
	active      bool = true
}

pub fn (mut n TWMNiko) tick(screen_height int) {
	if !n.moved { n.pos.y++ }
	n.moved = !n.moved
	n.timer++
	if n.timer >= 16 {
		n.timer = 0
		n.frame = (n.frame + 1) % 4
	}
	if n.pos.y > screen_height { n.active = false }
}

pub fn (n TWMNiko) draw() []SpriteDraw {
	frame := [1, 2, 3, 2][n.frame]
	base := 'the_world_machine/journal/niko/'
	if n.solstice { return [
			SpriteDraw{
				asset:    base + 'niko_finale${frame}'
				position: n.pos
				scale_x:  2
				scale_y:  2
			},
		] }
	prefix := if n.entity_niko { 'en' } else { 'niko' }
	return [
		SpriteDraw{
			asset:    base + '${prefix}${frame}'
			position: n.pos
			scale_x:  2
			scale_y:  2
		},
		SpriteDraw{
			asset:    base + 'niko_lightmap${frame}'
			position: n.pos.scale(2)
			blend:    .additive
		},
	]
}
