// Source: src/TWM/MusicNoteManager.cs
module gamescript

pub struct MusicNoteManager {
pub mut:
	notes []MusicNote
}

pub fn (mut m MusicNoteManager) update() {
	for mut note in m.notes {
		note.update()
	}
	m.notes = m.notes.filter(it.is_alive())
}

pub fn (m MusicNoteManager) draw_state(window_pos Vec2) []ColoredSpriteDraw {
	mut commands := []ColoredSpriteDraw{}
	for note in m.notes {
		commands << note.draw_state(window_pos)
	}
	return commands
}

pub fn (mut m MusicNoteManager) spawn_note(pos Vec2, mut rng RandomSource) ! {
	m.notes << new_music_note(pos, mut rng)!
}
