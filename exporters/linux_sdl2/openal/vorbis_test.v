module openal

fn test_decode_vorbis_at_native_rate() {
	pcm := decode_vorbis('game/gamedata/music/30 Factory.ogg')!
	assert pcm.sample_rate == 44100
	assert pcm.channels == 2
	assert pcm.vorbis.len == 8_135_248
	assert pcm.vorbis.any(it != 0)
}

fn test_decode_world_machine_boot_sound() {
	pcm := decode_pcm('game/gamedata/sfx/twm_startup.wav', C.SF_FORMAT_WAV, C.SF_FORMAT_FLOAT)!
	assert pcm.sample_rate == 44100
	assert pcm.channels == 2
	assert pcm.samples.any(it > 1024)
}

fn test_someplace_i_know_positive_peak_does_not_wrap() {
	pcm := decode_vorbis('game/gamedata/music/SomeplaceIKnow.ogg')!
	before := pcm.vorbis[52_327 * 2 + 1]
	peak := pcm.vorbis[52_328 * 2 + 1]
	assert before > 0 && before < 1
	assert peak > 1
	assert vorbis_to_pcm16([peak, -peak]) == [i16(32767), i16(-32768)]
}
