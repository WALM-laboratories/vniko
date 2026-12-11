module openal

import os
import core
import time

#flag -lopenal
#include <AL/al.h>
#include <AL/alc.h>
#include <AL/alext.h>

fn C.alcOpenDevice(deviceSpecifier &char) voidptr
fn C.alcCreateContext(device voidptr, attrlist &int) voidptr
fn C.alcMakeContextCurrent(context voidptr) i8
fn C.alcDestroyContext(context voidptr)
fn C.alcCloseDevice(device voidptr) i8
fn C.alGenBuffers(n int, buffers &u32)
fn C.alGenSources(n int, sources &u32)
fn C.alDeleteSources(n int, sources &u32)
fn C.alBufferData(buffer u32, format int, data voidptr, size int, freq int)
fn C.alSourcePause(source u32)
fn C.alSourcePlay(source u32)
fn C.alSourceStop(source u32)
fn C.alSourcei(source u32, param int, value int)
fn C.alSourcef(source u32, param int, value f32)
fn C.alListenerf(param int, value f32)
fn C.alGetSourcei(source u32, param int, value &int)
fn C.alGetError() int
fn C.alIsExtensionPresent(name &char) i8

const max_effect_voices = 32

struct EffectVoice {
	source u32
	buffer u32
}

pub struct AlPlayer {
	dir string
mut:
	device        voidptr
	ctx           voidptr
	ok            bool
	source        u32
	buffer        u32
	effect_source u32
	effect_buffer u32
	effect_voices []EffectVoice
	jingle_source u32
	jingle_buffer u32
	bgs_source    u32
	bgs_buffer    u32
	boot_sounds   map[string]AudioPcm
}

pub fn new_player(dir string) AlPlayer {
	return AlPlayer{
		dir: dir
	}
}

pub fn (mut p AlPlayer) open() bool {
	if p.ok {
		return true
	}
	// OpenAL Soft reads this before opening its first device.
	if os.getenv('ALSOFT_DRIVERS') == '' {
		os.setenv('ALSOFT_DRIVERS', 'pipewire,pulse', true)
	}
	dev := C.alcOpenDevice(unsafe { nil })
	if dev == 0 {
		p.ok = false
		return false
	}
	ctx := C.alcCreateContext(dev, unsafe { &int(nil) })
	if ctx == 0 {
		C.alcCloseDevice(dev)
		p.ok = false
		return false
	}
	if C.alcMakeContextCurrent(ctx) == 0 {
		C.alcDestroyContext(ctx)
		C.alcCloseDevice(dev)
		return false
	}
	mut buf := u32(0)
	mut src := u32(0)
	C.alGenBuffers(1, &buf)
	C.alGenSources(1, &src)
	C.alGenBuffers(1, &p.effect_buffer)
	C.alGenSources(1, &p.effect_source)
	C.alGenBuffers(1, &p.jingle_buffer)
	C.alGenSources(1, &p.jingle_source)
	C.alGenBuffers(1, &p.bgs_buffer)
	C.alGenSources(1, &p.bgs_source)
	p.device = dev
	p.ctx = ctx
	p.buffer = buf
	p.source = src
	p.ok = buf != 0 && src != 0 && p.effect_buffer != 0 && p.effect_source != 0
		&& p.jingle_buffer != 0 && p.jingle_source != 0 && p.bgs_buffer != 0 && p.bgs_source != 0
		&& C.alGetError() == C.AL_NO_ERROR
	if !p.ok {
		p.close()
	}
	return p.ok
}

// state_str reports the real source state from the host AL query.
pub fn (p AlPlayer) state_str() string {
	if !p.ok {
		return 'no-player'
	}
	mut st := int(0)
	C.alGetSourcei(p.source, C.AL_SOURCE_STATE, &st)
	return match st {
		C.AL_PLAYING { 'playing' }
		C.AL_STOPPED { 'stopped' }
		C.AL_PAUSED { 'paused' }
		C.AL_INITIAL { 'initial' }
		else { 'state=0x${st.hex()}' }
	}
}

pub fn (mut p AlPlayer) play_music(track core.AudioTrack) !int {
	return p.play_track(os.join_path(p.dir, track.name), 1.0, 1.0, false)
}

pub fn (mut p AlPlayer) play_bgm(track core.AudioTrack, bgm core.MapBgm) !int {
	return p.play_track(os.join_path(p.dir, track.name), f32(bgm.volume) / 100,
		f32(bgm.pitch) / 100, true)
}

pub fn (mut p AlPlayer) play_jingle(path string, volume int, pitch int) !int {
	if !p.open() {
		return error('OpenAL could not open a playback device')
	}
	pcm := decode_vorbis(path)!
	return play_pcm(p.jingle_source, p.jingle_buffer, pcm, f32(volume) / 100, f32(pitch) / 100,
		false)
}

// play_wav_jingle plays a WAV on the jingle source and returns its PCM size and duration.
pub fn (mut p AlPlayer) play_wav_jingle(path string) !(int, time.Duration) {
	if !p.open() {
		return error('OpenAL could not open a playback device')
	}
	pcm := decode_pcm(path, C.SF_FORMAT_WAV, 0)!
	size := play_pcm(p.jingle_source, p.jingle_buffer, pcm, 1, 1, false)!
	duration := i64(pcm.samples.len) * time.second / (pcm.channels * pcm.sample_rate)
	return size, duration
}

// stop_jingle stops the jingle source and leaves music and effects alone.
pub fn (p AlPlayer) stop_jingle() {
	if p.ok {
		C.alSourceStop(p.jingle_source)
	}
}

pub fn (mut p AlPlayer) play_boot_sound(path string) !int {
	if !p.open() {
		return error('OpenAL could not open a playback device')
	}
	p.preload_boot_sound(path)!
	pcm := p.boot_sounds[path]
	return p.play_effect_pcm(pcm, 1.0, 1.0)
}

pub fn (mut p AlPlayer) preload_boot_sound(path string) ! {
	if path !in p.boot_sounds {
		p.boot_sounds[path] = decode_pcm(path, C.SF_FORMAT_WAV, 0)!
	}
}

fn (mut p AlPlayer) play_track(path string, gain f32, pitch f32, looping bool) !int {
	if !p.ok {
		return error('OpenAL could not open a playback device (ALSOFT_DRIVERS=${os.getenv('ALSOFT_DRIVERS')})')
	}
	pcm := decode_vorbis(path)!
	return play_pcm(p.source, p.buffer, pcm, gain, pitch, looping)
}

pub fn (mut p AlPlayer) play_effect(path string, volume int, pitch int) !int {
	if !p.open() {
		return error('OpenAL could not open a playback device')
	}
	p.preload_boot_sound(path)!
	return p.play_effect_pcm(p.boot_sounds[path], f32(volume) / 100, f32(pitch) / 100)
}

// Never recycle a voice while it is audible. On saturation drop the new effect,
// not the currently playing sound. Music, BGS and jingles have separate sources.
fn (mut p AlPlayer) play_effect_pcm(pcm AudioPcm, gain f32, pitch f32) !int {
	if p.effect_voices.len == 0 {
		p.effect_voices << EffectVoice{p.effect_source, p.effect_buffer}
	}
	for voice in p.effect_voices {
		mut state := 0
		C.alGetSourcei(voice.source, C.AL_SOURCE_STATE, &state)
		if state == C.AL_INITIAL || state == C.AL_STOPPED {
			return play_pcm(voice.source, voice.buffer, pcm, gain, pitch, false)
		}
	}
	if p.effect_voices.len >= max_effect_voices { return 0 }
	mut source := u32(0)
	mut buffer := u32(0)
	C.alGetError()
	C.alGenSources(1, &source)
	if C.alGetError() != C.AL_NO_ERROR || source == 0 { return 0 }
	C.alGenBuffers(1, &buffer)
	if C.alGetError() != C.AL_NO_ERROR || buffer == 0 {
		C.alDeleteSources(1, &source)
		return 0
	}
	p.effect_voices << EffectVoice{source, buffer}
	return play_pcm(source, buffer, pcm, gain, pitch, false)
}

fn play_pcm(source u32, buffer u32, pcm AudioPcm, gain f32, pitch f32, looping bool) !int {
	if pcm.vorbis.len > 0 && C.alIsExtensionPresent(c'AL_EXT_FLOAT32') != 0 {
		format := if pcm.channels == 1 { C.AL_FORMAT_MONO_FLOAT32 } else { C.AL_FORMAT_STEREO_FLOAT32 }
		return play_buffer(source, buffer, pcm.vorbis.data, pcm.vorbis.len * 4,
			pcm.sample_rate, format, gain, pitch, looping)
	}
	samples := if pcm.vorbis.len > 0 { vorbis_to_pcm16(pcm.vorbis) } else { pcm.samples }
	format := if pcm.channels == 1 { C.AL_FORMAT_MONO16 } else { C.AL_FORMAT_STEREO16 }
	return play_buffer(source, buffer, samples.data, samples.len * 2, pcm.sample_rate,
		format, gain, pitch, looping)
}

fn play_buffer(source u32, buffer u32, samples voidptr, size int, rate int, format int, gain f32, pitch f32, looping bool) !int {
	C.alGetError()
	C.alSourceStop(source)
	C.alSourcei(source, C.AL_BUFFER, 0)
	C.alBufferData(buffer, format, samples, size, rate)
	C.alSourcei(source, C.AL_BUFFER, int(buffer))
	C.alSourcef(source, C.AL_GAIN, gain)
	C.alSourcef(source, C.AL_PITCH, pitch)
	C.alSourcei(source, C.AL_LOOPING, if looping { C.AL_TRUE } else { C.AL_FALSE })
	code := C.alGetError()
	if code != C.AL_NO_ERROR {
		return error('OpenAL buffer upload or attachment failed (0x${code.hex()})')
	}
	C.alSourcePlay(source)
	play_code := C.alGetError()
	if play_code != C.AL_NO_ERROR {
		return error('OpenAL playback failed (0x${play_code.hex()})')
	}
	return size
}

pub fn (p AlPlayer) stop_effect() {
	if p.ok {
		for voice in p.effect_voices {
			C.alSourceStop(voice.source)
		}
	}
}

pub fn (p AlPlayer) set_song_gain(gain f32) {
	if p.ok {
		C.alSourcef(p.source, C.AL_GAIN, gain)
	}
}

pub fn (mut p AlPlayer) stop() {
	if p.ok {
		C.alSourceStop(p.source)
	}
}

pub fn (mut p AlPlayer) set_volume(v f32) {
	if p.ok {
		C.alListenerf(C.AL_GAIN, v)
	}
}

pub fn (mut p AlPlayer) close() {
	if p.ctx != 0 {
		C.alcMakeContextCurrent(unsafe { nil })
		C.alcDestroyContext(p.ctx)
		p.ctx = unsafe { nil }
		C.alcCloseDevice(p.device)
		p.device = unsafe { nil }
	}
	p.effect_voices.clear()
	p.effect_source = 0
	p.effect_buffer = 0
	p.ok = false
}

// BGS is a separate looping WAV source, not the BGM or one-shot SFX.
pub fn (mut p AlPlayer) play_bgs(path string, volume int, pitch int) !int {
	if !p.open() { return error('OpenAL could not open a playback device') }
	pcm := decode_pcm(path, C.SF_FORMAT_WAV, 0)!
	return play_pcm(p.bgs_source, p.bgs_buffer, pcm, f32(volume) / 100, f32(pitch) / 100, true)
}

pub fn (p AlPlayer) stop_bgs() {
	if p.ok { C.alSourceStop(p.bgs_source) }
}

pub fn (p AlPlayer) set_bgs_gain(gain f32) {
	if p.ok { C.alSourcef(p.bgs_source, C.AL_GAIN, gain) }
}

pub fn (p AlPlayer) pause_song() {
	if p.ok { C.alSourcePause(p.source) }
}

pub fn (p AlPlayer) resume_song() {
	if p.ok && p.state_str() == 'paused' { C.alSourcePlay(p.source) }
}

pub fn (p AlPlayer) jingle_playing() bool {
	if !p.ok { return false }
	mut state := 0
	C.alGetSourcei(p.jingle_source, C.AL_SOURCE_STATE, &state)
	return state == C.AL_PLAYING
}

pub fn (p AlPlayer) set_song_pitch(pitch f32) {
	if p.ok { C.alSourcef(p.source, C.AL_PITCH, pitch) }
}
