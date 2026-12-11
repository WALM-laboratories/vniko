module gamescript

pub struct Picture {
pub mut:
	data PictureSaveData
	size Vec2
	tone GameTone
mut:
	start         PictureSaveData
	target        PictureSaveData
	move_timer    int
	move_duration int
	start_tone    GameTone
	target_tone   GameTone
	tone_timer    int
	tone_duration int
}

fn picture_lerp(a f32, b f32, t f32) f32 {
	return a + (b - a) * t
}

pub fn (mut p Picture) move(duration int, target PictureSaveData) {
	p.start = p.data
	p.target = target
	p.data.is_pos_center = target.is_pos_center
	p.data.blend_mode = target.blend_mode
	p.move_timer = 0
	p.move_duration = duration
	// Original leaves geometry unchanged for zero duration.
}

pub fn (mut p Picture) shift_tone(tone GameTone, duration int) {
	p.tone_timer = 0
	p.tone_duration = duration
	p.start_tone = p.tone
	p.target_tone = tone
	if duration <= 0 { p.tone = tone }
}

pub fn (mut p Picture) update() {
	if p.move_duration > 0 {
		p.move_timer++
		if p.move_timer >= p.move_duration {
			p.data.pos = p.target.pos
			p.data.x_scale = p.target.x_scale
			p.data.y_scale = p.target.y_scale
			p.data.opacity = p.target.opacity
			p.move_timer = 0
			p.move_duration = 0
		} else {
			t := f32(p.move_timer) / f32(p.move_duration)
			p.data.pos = Vec2{int(picture_lerp(f32(p.start.pos.x), f32(p.target.pos.x), t)), int(picture_lerp(f32(p.start.pos.y),
				f32(p.target.pos.y), t))}
			p.data.x_scale = picture_lerp(p.start.x_scale, p.target.x_scale, t)
			p.data.y_scale = picture_lerp(p.start.y_scale, p.target.y_scale, t)
			p.data.opacity = int(picture_lerp(f32(p.start.opacity), f32(p.target.opacity), t))
		}
	}
	if p.tone_duration > 0 {
		p.tone_timer++
		if p.tone_timer >= p.tone_duration {
			p.tone = p.target_tone
			p.tone_timer = 0
			p.tone_duration = 0
		} else {
			t := f32(p.tone_timer) / f32(p.tone_duration)
			p.tone = p.start_tone.scale(1 - t) + p.target_tone.scale(t)
		}
	}
}

pub struct PictureDraw {
pub:
	sprite SpriteDraw
	tone   GameTone
	id     int
}

pub fn (p Picture) draw_state() ?PictureDraw {
	if p.data.opacity <= 0 { return none }
	mut pos := p.data.pos
	if p.data.is_pos_center {
		// Match original: x_scale is used on both axes for centering.
		pos.x -= int(f32(p.size.x) * p.data.x_scale / 2)
		pos.y -= int(f32(p.size.y) * p.data.x_scale / 2)
	}
	return PictureDraw{
		id:     p.data.id
		tone:   p.tone
		sprite: SpriteDraw{
			asset:    'pictures/' + p.data.name
			position: pos
			source:   Rect{0, 0, p.size.x, p.size.y}
			scale_x:  p.data.x_scale
			scale_y:  p.data.y_scale
			opacity:  f32(p.data.opacity) / 255
			blend:    p.data.blend_mode
		}
	}
}

pub struct PictureManager {
pub mut:
	pictures     map[int]Picture
	unlocked_cgs []string
}

pub fn (mut m PictureManager) show(data PictureSaveData, size Vec2) {
	m.pictures[data.id] = Picture{
		data: data
		size: size
	}
	m.unlocked_cgs << data.name
}

pub fn (mut m PictureManager) take_cg_requests() []string {
	result := m.unlocked_cgs.clone()
	m.unlocked_cgs.clear()
	return result
}

pub fn (mut m PictureManager) erase(id int) {
	m.pictures.delete(id)
}

pub fn (mut m PictureManager) move(id int, duration int, target PictureSaveData) {
	if id in m.pictures { m.pictures[id].move(duration, target) }
}

pub fn (mut m PictureManager) shift_tone(id int, tone GameTone, duration int) {
	if id in m.pictures { m.pictures[id].shift_tone(tone, duration) }
}

pub fn (mut m PictureManager) update() {
	for _, mut picture in m.pictures {
		picture.update()
	}
}

pub fn (m PictureManager) save_data() []PictureSaveData {
	mut ids := m.pictures.keys()
	ids.sort()
	mut result := []PictureSaveData{}
	for id in ids {
		result << m.pictures[id].data
	}
	return result
}

pub fn (m PictureManager) draw_states() []PictureDraw {
	mut ids := m.pictures.keys()
	ids.sort()
	mut result := []PictureDraw{}
	for id in ids {
		if draw := m.pictures[id].draw_state() { result << draw }
	}
	return result
}

pub fn (mut m PictureManager) load_data(data []PictureSaveData, sizes map[string]Vec2) ! {
	for item in data {
		if item.name !in sizes { return error('missing picture size: ' + item.name) }
	}
	m.pictures.clear()
	for item in data {
		m.show(item, sizes[item.name])
	}
}
