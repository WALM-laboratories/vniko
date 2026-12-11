module openal

import core
import os
import time

fn C.psp_game_audio_open() int
fn C.psp_game_audio_close()
fn C.psp_game_audio_play(slot int, path &char, music_me &char, gain f32, pitch f32, looping int, wav int, duration &int) int
fn C.psp_game_audio_control(slot int, command int, value f32) int

enum Voice { song ambient jingle effect }
enum Control { state stop gain pitch pause }

pub struct AlPlayer {
	dir string
}

pub fn new_player(dir string) AlPlayer {
	return AlPlayer{dir: dir}
}

pub fn (mut p AlPlayer) open() bool {
	return C.psp_game_audio_open() == 0
}

fn control(voice Voice, command Control, value f32) int {
	return C.psp_game_audio_control(int(voice), int(command), value)
}

fn play(voice Voice, path string, gain f32, pitch f32, looping bool, wav bool, duration &int) !int {
	music_me := if voice == .song {
		os.join_path(os.dir(os.dir(path)), 'music-me', os.file_name(path).all_before_last('.') + '.pspm')
	} else { '' }
	count := C.psp_game_audio_play(int(voice), &char(path.str), &char(music_me.str), gain, pitch,
		int(looping), int(wav), duration)
	if count < 0 {
		return error('PSP audio: could not play ${path}')
	}
	return count
}

pub fn (p AlPlayer) state_str() string {
	return match control(.song, .state, 0) {
		1 { 'playing' }
		2 { 'paused' }
		else { 'stopped' }
	}
}

pub fn (mut p AlPlayer) play_music(track core.AudioTrack) !int {
	return play(.song, os.join_path(p.dir, track.name), 1, 1, false, false, unsafe { nil })
}

pub fn (mut p AlPlayer) play_bgm(track core.AudioTrack, bgm core.MapBgm) !int {
	return play(.song, os.join_path(p.dir, track.name), f32(bgm.volume) / 100,
		f32(bgm.pitch) / 100, true, false, unsafe { nil })
}

pub fn (mut p AlPlayer) play_jingle(path string, volume int, pitch int) !int {
	return play(.jingle, path, f32(volume) / 100, f32(pitch) / 100, false, false, unsafe { nil })
}

pub fn (mut p AlPlayer) play_wav_jingle(path string) !(int, time.Duration) {
	mut millis := 0
	bytes := play(.jingle, path, 1, 1, false, true, &millis)!
	return bytes, time.Duration(millis) * time.millisecond
}

pub fn (p AlPlayer) stop_jingle() {
	control(.jingle, .stop, 0)
}

pub fn (mut p AlPlayer) play_boot_sound(path string) !int {
	return p.play_effect(path, 100, 100)
}

fn C.psp_game_audio_preload_menu_cursor(path &char)

pub fn (mut p AlPlayer) preload_boot_sound(path string) ! {
	if path.ends_with('/menu_cursor.wav') {
		C.psp_game_audio_preload_menu_cursor(path.str)
	}
}

pub fn (mut p AlPlayer) play_effect(path string, volume int, pitch int) !int {
	return play(.effect, path, f32(volume) / 100, f32(pitch) / 100, false, true, unsafe { nil })
}

pub fn (p AlPlayer) stop_effect() {
	control(.effect, .stop, 0)
}

pub fn (p AlPlayer) set_song_gain(gain f32) {
	control(.song, .gain, gain)
}

pub fn (mut p AlPlayer) stop() {
	control(.song, .stop, 0)
}

pub fn (mut p AlPlayer) set_volume(v f32) {
	p.set_song_gain(v)
}

pub fn (mut p AlPlayer) close() {
	C.psp_game_audio_close()
}

pub fn (mut p AlPlayer) play_bgs(path string, volume int, pitch int) !int {
	return play(.ambient, path, f32(volume) / 100, f32(pitch) / 100, true, true, unsafe { nil })
}

pub fn (p AlPlayer) stop_bgs() {
	control(.ambient, .stop, 0)
}

pub fn (p AlPlayer) set_bgs_gain(gain f32) {
	control(.ambient, .gain, gain)
}

pub fn (mut p AlPlayer) pause_song() {
	control(.song, .pause, 1)
}

pub fn (mut p AlPlayer) resume_song() {
	control(.song, .pause, 0)
}

pub fn (p AlPlayer) jingle_playing() bool {
	return control(.jingle, .state, 0) == 1
}

pub fn (mut p AlPlayer) set_song_pitch(pitch f32) {
	control(.song, .pitch, pitch)
}
