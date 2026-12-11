module openal

import os

// Null output uses the real OpenAL mixer and the original Ogg asset, without
// requiring a physical audio device. AL_SAMPLE_OFFSET is in PCM frames.
fn test_song_parameters_and_resume_do_not_rewind() {
	os.setenv('ALSOFT_DRIVERS', 'null', true)
	mut p := new_player('game/gamedata/music')
	assert p.open()
	defer { p.close() }
	p.play_track('game/gamedata/music/SomeplaceIKnow.ogg', 0.9, 0.9, true)!
	C.alSourcei(p.source, C.AL_SAMPLE_OFFSET, 44100 * 30)
	p.set_song_pitch(1.25)
	p.set_song_gain(0.4)
	p.resume_song() // already playing: must be a no-op, not alSourcePlay
	mut offset := 0
	C.alGetSourcei(p.source, C.AL_SAMPLE_OFFSET, &offset)
	assert offset >= 44100 * 29
	p.pause_song()
	assert p.state_str() == 'paused'
	C.alGetSourcei(p.source, C.AL_SAMPLE_OFFSET, &offset)
	p.set_song_pitch(0.75)
	p.set_song_gain(0.6)
	mut paused_offset := 0
	C.alGetSourcei(p.source, C.AL_SAMPLE_OFFSET, &paused_offset)
	assert paused_offset == offset
	assert p.state_str() == 'paused'
	p.resume_song()
	assert p.state_str() == 'playing'
	C.alGetSourcei(p.source, C.AL_SAMPLE_OFFSET, &offset)
	assert offset >= paused_offset
	p.stop()
	p.resume_song() // stopped: must not start an old track
	assert p.state_str() == 'stopped'
}
