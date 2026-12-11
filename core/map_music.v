module core

import x.json2

pub struct MapMusic {
pub:
	autoplay_bgm bool
	bgm          MapBgm
}

pub struct MapBgm {
pub:
	name   string
	volume int = 100
	pitch  int = 100
}

pub fn parse_map_music(text string) !MapMusic {
	music := json2.decode[MapMusic](text)!
	if music.bgm.volume < 0 || music.bgm.volume > 100 || music.bgm.pitch <= 0 {
		return error('Invalid map music volume or pitch')
	}
	return music
}

pub fn (music MapMusic) autoplay_track(tracks []AudioTrack) ?AudioTrack {
	if !music.autoplay_bgm || music.bgm.name == '' {
		return none
	}
	name := music.bgm.name.to_lower() + '.ogg'
	for track in tracks {
		if track.name.to_lower() == name {
			return track
		}
	}
	return none
}
