module main

import os
import core
import exporters.linux_sdl2.openal
import time

fn main() {
	if os.args.len > 1 && os.args[1] == '--play-first' {
		play_first_mode() or {
			eprintln(err)
			exit(1)
		}
		return
	}
	interactive_mode()
}

fn music_dir() string {
	return os.join_path(os.getwd(), 'game/gamedata/music')
}

fn real_names() []string {
	mut names := []string{}
	for f in os.ls(music_dir()) or { []string{} } {
		if f.ends_with('.ogg') {
			names << f
		}
	}
	names.sort()
	return names
}

fn print_list(names []string, kind string) {
	println('audio: tracks=${names.len} kind=${kind} dir=${music_dir()}')
	for i, n in names {
		println('  ${i + 1:3d}  ${n}')
	}
}

fn pick(names []string, q string) ?int {
	qtrim := q.trim_space()
	if qtrim == '' {
		return none
	}
	if qtrim.is_int() {
		idx := qtrim.int() - 1
		if idx >= 0 && idx < names.len {
			return idx
		}
		return none
	}
	for i, n in names {
		if n.to_lower().contains(qtrim.to_lower()) {
			return i
		}
	}
	return none
}

fn play_first_mode() ! {
	names := real_names()
	if names.len == 0 {
		println('audio: tracks=0 dir=${music_dir()} play=no-files rc=2')
		exit(2)
	}
	tracks := core.audio_tracks_from_names(names)
	first := core.audio_first_bgm(tracks)
	idx := names.index(first)
	if idx < 0 {
		return error('No BGM track in ${music_dir()}')
	}
	mut p := openal.new_player(music_dir())
	p.open()
	defer {
		p.close()
	}
	bytes := core.play_music(mut p, tracks, first)!
	st := p.state_str()
	println('audio: backend=openal drivers=${os.getenv('ALSOFT_DRIVERS')} play="${first}" decoded_s16_bytes=${bytes} source_state=${st}')
	if st != 'playing' {
		return error('OpenAL source did not start')
	}
	// Give the preview time to reach the selected sink.
	time.sleep(8 * time.second)
}

fn interactive_mode() {
	names := real_names()
	if names.len == 0 {
		println('audio: tracks=0 dir=${music_dir()} — no .ogg in the real dir')
		return
	}
	tracks := core.audio_tracks_from_names(names)
	mut p := openal.new_player(music_dir())
	alc_ok := p.open()
	println('audio: backend=openal drivers=${os.getenv('ALSOFT_DRIVERS')} tracks=${names.len} alc=${alc_ok}')
	println('commands: list | bgm | amb | <number> | <substring> | p( play current) | s(stop) | v 0..1 | n(ext) | b(prev) | q(uit)')
	mut current := 0
	for {
		print('> ')
		line := os.get_line().trim_space()
		if line == 'q' {
			break
		}
		if line == 'list' {
			print_list(names, 'all')
			continue
		}
		if line == 'bgm' {
			bgm := tracks.filter(it.kind == 'bgm').map(it.name)
			print_list(bgm, 'bgm')
			continue
		}
		if line == 'amb' {
			amb := tracks.filter(it.kind == 'ambience').map(it.name)
			print_list(amb, 'ambience')
			continue
		}
		if line == 'p' {
			bytes := core.play_music(mut p, tracks, names[current]) or {
				eprintln('audio: ${err}')
				continue
			}
			st := p.state_str()
			println('audio: play="${names[current]}" decoded_s16_bytes=${bytes} source_state=${st}')
			continue
		}
		if line == 's' {
			p.stop()
			println('audio: stop source_stop')
			continue
		}
		if line.starts_with('v ') {
			v := if line.len > 2 { line[2..].trim_space().f32() } else { 0.5 }
			p.set_volume(v)
			println('audio: volume=${v} (alListenerf AL_GAIN on live context)')
			continue
		}
		if line == 'n' {
			current = (current + 1) % names.len
			println('audio: current=${current + 1}/${names.len} "${names[current]}"')
			continue
		}
		if line == 'b' {
			current = (current - 1 + names.len) % names.len
			println('audio: current=${current + 1}/${names.len} "${names[current]}"')
			continue
		}
		if q := pick(names, line) {
			current = q
			println('audio: current=${current + 1}/${names.len} "${names[current]}"')
		} else {
			println('audio: no match for "${line}" (type list / bgm / amb)')
		}
	}
	p.stop()
	p.close()
	println('audio: closed alc teardown done')
}
