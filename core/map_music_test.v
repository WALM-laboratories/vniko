module core

import os

fn test_map_music_reads_real_autoplay_settings() {
	tracks := audio_tracks_from_names(['Phosphor.ogg', 'MinesAmbience.ogg'])
	music := parse_map_music(os.read_file('game/gamedata/maps/music_map12.json')!)!
	track := music.autoplay_track(tracks) or { panic('map12 should autoplay Phosphor') }
	assert track.name == 'Phosphor.ogg'
	assert music.bgm.volume == 100
	assert music.bgm.pitch == 50
	disabled := parse_map_music(os.read_file('game/gamedata/maps/music_map102.json')!)!
	assert disabled.bgm.name == 'MinesAmbience'
	assert disabled.autoplay_track(tracks) == none
}

fn test_shipped_map_music_resolves_every_nonempty_autoplay_track() {
	tracks := audio_tracks_from_names(os.ls('game/gamedata/music')!)
	files := os.glob('game/gamedata/maps/music_map*.json')!
	mut playable := 0
	mut empty := 0
	for path in files {
		music := parse_map_music(os.read_file(path)!)!
		if !music.autoplay_bgm {
			continue
		}
		if music.bgm.name == '' {
			empty++
			assert music.autoplay_track(tracks) == none
		} else {
			assert music.autoplay_track(tracks) != none, path
			playable++
		}
	}
	assert files.len == 263
	assert playable == 107
	assert empty == 2
}
