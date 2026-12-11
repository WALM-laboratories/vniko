module core

// AudioTrack is a named music entry from game/gamedata/music.
pub struct AudioTrack {
pub:
	name string
	kind string // 'bgm' | 'ambience' | 'sfx' (from the real file name)
}

// audio_is_track_name keeps only real music/ambience file names the
// shipped dir actually carries (ogg in gamedata/music).
pub fn audio_is_track_name(name string) bool {
	return name.to_lower().ends_with('.ogg')
}

// audio_kind_from_name classifies a real file name by the prefixes the
// dir actually uses (ambience*, MinesAmbience*, Factory* ...).
pub fn audio_kind_from_name(name string) string {
	l := name.to_lower()
	if l.starts_with('ambience') || l.contains('ambience') {
		return 'ambience'
	}
	return 'bgm'
}

// audio_tracks_from_names is the kernel's pure audio registry: it takes
// the real name list the host read (exporter/test FS, one real site
// each), filters to the shipped extensions, classifies by the real
// prefixes, de-duplicates and sorts. Nothing is fabricated; an empty
// dir yields an empty registry (honest no-music state).
pub fn audio_tracks_from_names(names []string) []AudioTrack {
	mut seen := map[string]bool{}
	mut out := []AudioTrack{}
	for n in names {
		if !audio_is_track_name(n) {
			continue
		}
		if seen[n] {
			continue
		}
		seen[n] = true
		out << AudioTrack{
			name: n
			kind: audio_kind_from_name(n)
		}
	}
	out.sort(a.name < b.name)
	return out
}

// audio_track_count is the headless-visible registry size (data
// derived, not a constant).
pub fn audio_track_count(tracks []AudioTrack) int {
	return tracks.len
}

// audio_first_bgm reports the first bgm-classified real track ('' when
// the dir carries none — no fabricated fallback).
pub fn audio_first_bgm(tracks []AudioTrack) string {
	for t in tracks {
		if t.kind == 'bgm' {
			return t.name
		}
	}
	return ''
}

// play_music resolves a catalog entry before handing it to the platform.
pub fn play_music(mut output MusicOutput, tracks []AudioTrack, name string) !int {
	for track in tracks {
		if track.name == name {
			return output.play_music(track)
		}
	}
	return error('Unknown music track: ${name}')
}

// NoAudio implements the legacy audio seam for callers without a backend.
pub struct NoAudio {}

pub fn no_audio() NoAudio {
	return NoAudio{}
}

pub fn (a NoAudio) play_sound(id int) {
	_ = a
	_ = id
}

pub fn (a NoAudio) stop_music() {
	_ = a
}

pub fn (a NoAudio) set_volume(v f32) {
	_ = a
	_ = v
}
