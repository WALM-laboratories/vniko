module gamescript

pub enum JukeboxNikoState {
	sleep
	jamming
	bopping
	blinking
}
pub enum JukeboxAudioAction {
	play
	stop
	pause
	resume
	update_parameters
}
pub struct JukeboxAudioRequest {
pub:
	action JukeboxAudioAction
	track  string
	volume f32 = 1
	pitch  f32 = 1
}

pub struct JukeboxWindow {
pub mut:
	window     TWMWindow
	tracks     []MusicPlayerTrack
	selected   string
	speed      int = 100
	volume     int = 100
	playing    bool
	paused     bool
	glitched   bool
	gram_timer f32
	gram_index int
	note_timer f32
	niko_state JukeboxNikoState
	niko_timer f32
	niko_index int
	niko_frame int
	notes      MusicNoteManager
mut:
	requests []JukeboxAudioRequest
}

pub fn new_jukebox_window(catalog []MusicPlayerTrack, unlocked []string, last string, glitched bool) JukeboxWindow {
	mut j := JukeboxWindow{
		window:   TWMWindow{
			icon:         'jukebox'
			title:        'musicbox_appname'
			content_size: Vec2{320, 220}
			buttons:      [.close, .minimize]
		}
		glitched: glitched
	}
	j.tracks = if glitched {
		catalog.filter(it.track_id == 'MyBurdenIsLight')
	} else {
		catalog.filter(it.track_id in unlocked)
	}
	j.tracks.sort(a.track_number < b.track_number)
	if j.tracks.len > 0 { j.select(if j.tracks.any(it.track_id == last) && !glitched {
			last
		} else {
			j.tracks[0].track_id
		})
	 }
	return j
}

pub fn (mut j JukeboxWindow) take_audio() []JukeboxAudioRequest {
	out := j.requests.clone()
	j.requests.clear()
	return out
}

fn (mut j JukeboxWindow) play() {
	if !j.tracks.any(it.track_id == j.selected) { return }
	j.requests << JukeboxAudioRequest{
		action: .play
		track:  if j.glitched { 'MyBurdenIsDead' } else { j.selected }
		volume: if j.glitched { f32(1) } else { f32(j.volume) / 100 }
		pitch:  if j.glitched { f32(1) } else { f32(j.speed) / 100 }
	}
	j.playing = true
}

fn (mut j JukeboxWindow) reset_niko(state JukeboxNikoState) {
	j.niko_state = state
	j.niko_timer = 0
	j.niko_index = 0
	j.niko_frame = 0
}

fn (mut j JukeboxWindow) pick_play(mut rng RandomSource) {
	j.reset_niko([JukeboxNikoState.jamming, .bopping, .blinking][rng.next_int(3)])
}

pub fn (mut j JukeboxWindow) stop() {
	j.requests << JukeboxAudioRequest{
		action: .stop
	}
	j.playing = false
	j.paused = false
	j.reset_niko(.sleep)
}

pub fn (mut j JukeboxWindow) toggle_play(mut rng RandomSource) {
	if j.playing && !j.paused {
		j.requests << JukeboxAudioRequest{
			action: .pause
		}
		j.paused = true
		j.reset_niko(.sleep)
	} else {
		if j.paused {
			j.requests << JukeboxAudioRequest{
				action: .resume
			}
			j.paused = false
		} else {
			j.play()
		}
		j.pick_play(mut rng)
	}
}

pub fn (mut j JukeboxWindow) restart(mut rng RandomSource) {
	was := j.playing && !j.paused
	j.stop()
	if was {
		j.play()
		j.pick_play(mut rng)
	}
}

pub fn (mut j JukeboxWindow) select(id string) {
	for t in j.tracks {
		if t.track_id == id {
			j.selected = id
			j.speed = t.default_speed
			if j.playing {
				j.play()
				if j.paused { j.requests << JukeboxAudioRequest{
						action: .pause
					} }
			}
			return
		}
	}
	j.stop()
}

pub fn (mut j JukeboxWindow) add_track(t MusicPlayerTrack) {
	if j.glitched { return }
	j.tracks << t
	j.tracks.sort(a.track_number < b.track_number)
	if j.selected == '' { j.select(j.tracks[0].track_id) }
}

// FMOD changes pitch/gain on the current channel. A slider is not a
// transport command: it must not seek, restart or briefly unpause the song.
fn (mut j JukeboxWindow) update_parameters() {
	if !j.glitched && j.playing {
		j.requests << JukeboxAudioRequest{
			action: .update_parameters
			track: j.selected
			volume: f32(j.volume) / 100
			pitch: f32(j.speed) / 100
		}
	}
}

pub fn (mut j JukeboxWindow) set_speed(speed int) {
	value := clamp_int(speed, 50, 150)
	if value == j.speed { return }
	j.speed = value
	j.update_parameters()
}

pub fn (mut j JukeboxWindow) set_volume(volume int) {
	value := clamp_int(volume, 0, 100)
	if value == j.volume { return }
	j.volume = value
	j.update_parameters()
}

pub fn (j JukeboxWindow) gram_frame() int {
	return [0, 1, 2, 3, 4, 3, 2, 1][j.gram_index % 8]
}

pub fn (mut j JukeboxWindow) tick(mut rng RandomSource) ! {
	step := f32(j.speed) / 100
	if j.playing && !j.paused {
		j.gram_timer += step
		j.note_timer += step
		if j.gram_timer >= 5 {
			j.gram_timer = 0
			j.gram_index = (j.gram_index + 1) % 8
		}
		if j.note_timer >= 30 {
			j.note_timer = 0
			if !j.glitched { j.notes.spawn_note(Vec2{152, 47}, mut rng)! }
		}
	}
	j.niko_timer += if j.niko_state == .sleep { f32(1) } else { step }
	times := match j.niko_state {
		.sleep { [60, 60] }
		.jamming { [15, 15, 15, 15] }
		.bopping { [10, 10, 10, 10] }
		.blinking { [110, 10, 50, 10] }
	}

	frames := match j.niko_state {
		.sleep { [0, 1] }
		.jamming { [0, 1, 2, 3] }
		.bopping { [6, 5, 4, 5] }
		.blinking { [0, 1, 2, 1] }
	}

	if j.niko_timer >= times[j.niko_index] {
		j.niko_timer = 0
		j.niko_index = (j.niko_index + 1) % times.len
		j.niko_frame = frames[j.niko_index]
	}
	j.notes.update()
}
