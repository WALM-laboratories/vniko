module main

import core.gamescript
import os
import time
import exporters.linux_sdl2.openal

@[typedef]
struct C.SDL_MouseButtonEvent {
	@type     u32
	timestamp u32
	window_id u32
	which     u32
	button    u8
	state     u8
	clicks    u8
	padding1  u8
	x         int
	y         int
}

@[typedef]
struct C.SDL_MouseWheelEvent {
	y         int
	direction u32
}

fn C.SDL_GetMouseState(x &int, y &int) u32
fn C.SDL_GetKeyboardState(count &int) &u8
fn C.SDL_GetScancodeFromKey(key int) int
fn C.SDL_SetTextureAlphaMod(texture voidptr, alpha u8) int
fn C.SDL_SetTextureColorMod(texture voidptr, r u8, g u8, b u8) int
fn C.SDL_SetRenderDrawBlendMode(renderer voidptr, mode int) int

struct FrameInput {
	main_menu     bool
	physical      PhysicalControls
	move_stick    gamescript.Vec2
	mouse_stick   gamescript.Vec2
	keyboard_used bool
	gamepad_used  bool
	confirm       bool
	cancel        bool
	left          bool
	right         bool
	up            bool
	down          bool
	run           bool
	inventory     bool
	quit_game     bool
	maximize      bool
	mash_text     bool
	wheel         int
	pointer       gamescript.PointerInput
}

fn (mut e Exporter) read_frame_input(inside_game bool) FrameInput {
	mut input := FrameInput{}
	mut clicked := false
	mut event := C.SDL_Event{}
	for C.SDL_PollEvent(&event) != 0 {
		kind := unsafe { event.@type }
		if kind == C.SDL_QUIT {
			if inside_game {
				input = FrameInput{
					...input
					quit_game: true
				}
			} else {
				e.quit = true
			}
		} else if kind == C.SDL_MOUSEBUTTONDOWN
			&& unsafe { event.button.button } == C.SDL_BUTTON_LEFT {
			clicked = true
		} else if kind == C.SDL_MOUSEWHEEL {
			wheel := unsafe { event.wheel.y }
			flipped := unsafe { event.wheel.direction } == C.SDL_MOUSEWHEEL_FLIPPED
			input = FrameInput{
				...input
				wheel: input.wheel + if flipped { -wheel } else { wheel }
			}
		}
	}
	mut x := 0
	mut y := 0
	buttons := C.SDL_GetMouseState(&x, &y)
	physical := e.native_controls.sample()
	pointer := e.logical_pointer(x, y) or { gamescript.Vec2{-1, -1} }
	return e.mapped_input(input, physical, pointer, buttons & 1 != 0, clicked)
}

fn (e Exporter) logical_pointer(x int, y int) ?gamescript.Vec2 {
	mut width, mut height := 0, 0
	C.SDL_RenderGetLogicalSize(e.renderer, &width, &height)
	mut lx, mut ly := f32(0), f32(0)
	C.SDL_RenderWindowToLogical(e.renderer, x, y, &lx, &ly)
	if lx < 0 || ly < 0 || lx >= width || ly >= height {
		return none
	}
	return gamescript.Vec2{int(lx), int(ly)}
}

fn (i FrameInput) logical_frame(boot_complete bool) gamescript.LogicalInputFrame {
	mut buttons := []gamescript.LogicalButton{}
	if i.confirm { buttons << .ok }
	if i.cancel { buttons << .cancel }
	if i.left { buttons << .left }
	if i.right { buttons << .right }
	if i.up { buttons << .up }
	if i.down { buttons << .down }
	if i.run { buttons << .run }
	if i.inventory { buttons << .inventory }
	if i.main_menu { buttons << .main_menu }
	if i.pointer.held { buttons << .mouse_button }
	if i.maximize { buttons << .fullscreen }
	if i.mash_text { buttons << .mash_text }
	return gamescript.LogicalInputFrame{
		buttons:       buttons
		keyboard_used: i.keyboard_used || (!i.gamepad_used && buttons.len > 0)
		gamepad_used:  i.gamepad_used
		move_stick:    i.move_stick
		mouse_stick:   i.mouse_stick
		boot_complete: boot_complete
	}
}

struct GameClock {
mut:
	timer time.StopWatch = time.new_stopwatch()
	ticks int
}

fn (mut clock GameClock) wait() {
	clock.ticks++
	remaining := clock.ticks * time.second / 60 - clock.timer.elapsed()
	if remaining > 0 {
		time.sleep(remaining)
	} else if remaining < -time.second / 30 {
		// Do not spend seconds rendering at maximum speed to catch up after
		// map loads, OS stalls or a missed vsync. No logical tick is skipped.
		clock.timer = time.new_stopwatch()
		clock.ticks = 0
	}
}

struct GameTexture {
	texture voidptr
	w       int
	h       int
}

struct GameAssets {
	wd       string
	renderer voidptr
mut:
	gamma      int             = 100
	ui_pointer gamescript.Vec2 = gamescript.Vec2{-1, -1}
	textures   map[string]GameTexture
	shaded     map[string][]ShadedTexture
	shade_sources map[string]XnbTexture
	shaded_serial u64
	shade_frame u64
	transient_shading bool
	shade_reuses u64
	shade_scratch []u8
	shaded_count int
	shaded_bytes i64
	shade_hits u64
	shade_misses u64
	resolved_language string
	resolved_names map[string]string
	missing_names map[string]string
	fonts      GameFonts
	resolver   TextureResolver
	language   string
}

fn (mut assets GameAssets) resolve_texture(path string) !string {
	if !assets.resolver.ready {
		assets.resolver.initialize(os.join_path(assets.wd, 'game/content'))!
	}
	if assets.resolved_language != assets.language {
		assets.resolved_names.clear()
		assets.missing_names.clear()
		assets.resolved_language = assets.language
	}
	if resolved := assets.resolved_names[path] { return resolved }
	if message := assets.missing_names[path] { return error(message) }
	resolved := assets.resolver.resolve(path, assets.language) or {
		assets.missing_names[path] = err.msg()
		return err
	}
	assets.resolved_names[path] = resolved
	return resolved
}

fn (mut assets GameAssets) exists(path string) bool {
	if assets.resolved_language == assets.language && path in assets.missing_names { return false }
	assets.resolve_texture(path) or { return false }
	return true
}

fn (mut assets GameAssets) load(path string) !GameTexture {
	if assets.gamma != 100 && assets.renderer != 0 {
		return assets.load_shaded(path, gamescript.tone_zero, 0)
	}
	return assets.load_plain(path)
}

fn (mut assets GameAssets) load_plain(path string) !GameTexture {
	resolved := assets.resolve_texture(path)!
	if texture := assets.textures[resolved] {
		return texture
	}
	image := load_xnb_file(resolved) or {
		return error('texture ${path}: resolved=${resolved}, locale=${assets.language}, stage=decode: ${err}')
	}
	return assets.upload(resolved, image)
}

fn (mut assets GameAssets) upload(path string, image XnbTexture) !GameTexture {
	mut handle := voidptr(unsafe { nil })
	if assets.renderer != 0 {
		mut exporter := Exporter{
			renderer: assets.renderer
		}
		handle = exporter.make_texture(image)
		if handle == 0 {
			return error('could not upload ${path}')
		}
	}
	texture := GameTexture{handle, image.w, image.h}
	assets.textures[path] = texture
	return texture
}

fn (mut assets GameAssets) close() {
	for _, asset in assets.textures {
		if asset.texture != 0 {
			C.SDL_DestroyTexture(asset.texture)
		}
	}
	assets.textures.clear()
	assets.fonts.catalog.clear()
	for _, variants in assets.shaded {
		for asset in variants {
			if asset.texture.texture != 0 { C.SDL_DestroyTexture(asset.texture.texture) }
		}
	}
	assets.shaded.clear()
	assets.shade_sources.clear()
	assets.shade_scratch = []u8{}
	assets.shaded_count = 0
	assets.shaded_bytes = 0
	assets.resolved_names.clear()
	assets.missing_names.clear()
}

fn draw_game_texture(renderer voidptr, tex GameTexture, src SdlRect, dst SdlRect, alpha u8, blend int, shade u8) {
	C.SDL_SetTextureBlendMode(tex.texture, blend)
	C.SDL_SetTextureAlphaMod(tex.texture, alpha)
	C.SDL_SetTextureColorMod(tex.texture, shade, shade, shade)
	C.SDL_RenderCopy(renderer, tex.texture, voidptr(&src), voidptr(&dst))
}

fn load_language_catalogs(wd string, mut locale gamescript.LanguageManager) ! {
	for file in locale.files() {
		locale.load_catalog(file, read_optional_game_file(os.join_path(wd, 'game/gamedata',
			file.path))!)!
	}
}

fn load_bios(wd string, code string) ![]string {
	mut scripts := []string{cap: 3}
	for name in ['bios.txt', 'bios2.txt', 'bios3.txt'] {
		rel := os.join_path(wd, 'game/gamedata/loc')
		source := os.read_file(os.join_path(rel, code, 'twm', name)) or {
			os.read_file(os.join_path(rel, 'en/twm', name))!
		}
		scripts << source.trim_string_left('\xef\xbb\xbf')
	}
	return scripts
}

struct WmeBootHost {
	gamepad_controls bool
	wd               string
	save_dir         string
	headless         bool
	window           voidptr
mut:
	assets         GameAssets
	splash         TwmSplash
	game_frame     GameTexture
	glitch_frame   GameTexture
	transition_frame GameTexture
	transition_serial u64
	transition_frame_valid bool
	masked_transition_frame GameTexture
	masked_transition_pixels []u8
	masked_transition_red []u8
	masked_transition_serial u64
	masked_transition_name string
	masked_transition_opacity int = -1
	desktop_frame  GameTexture
	locale         gamescript.LanguageManager
	audio          openal.AlPlayer
	sounds         []string
	sound_index    int
	texture_queue  []string
	texture_index  int
	desktop_ready  bool
	restarting     bool
	bgm_percent    int = 100
	sfx_percent    int = 100
	bgm_fade       gamescript.BgmFade
	music_effect_active bool
	song           gamescript.AudioFile
	memorized_song gamescript.AudioFile
	bgs            gamescript.AudioFile
	memorized_bgs  gamescript.AudioFile
	bgs_fade_left  int
	bgs_fade_total int
	bgs_fade_gain  f32
}

// Original FmodManager.PlaySong changes parameters in-place for the same song.
fn (mut host WmeBootHost) play_song(name string, volume int, pitch int) ! {
	state := host.audio.state_str()
	same := host.song.name == name && name != '' && state in ['playing', 'paused']
	if os.getenv('ONESHOT_AUDIO_TRACE') == '1' {
		eprintln('audio BGM: ${name} volume=${volume} pitch=${pitch} same=${same} state=${state}')
	}
	host.bgm_fade = gamescript.BgmFade{}
	if !host.headless {
		if name == '' {
			host.audio.stop()
		} else if same {
			host.audio.set_song_pitch(f32(pitch) / 100)
			if state == 'paused' { host.audio.resume_song() }
		} else {
			// Start muted if a music effect currently owns the audible music channel.
			gain := if host.music_effect_active { 0 } else { volume * host.bgm_percent / 100 }
			play_game_song(mut host.audio, name, gain, pitch) or {
				eprintln('audio: ${err}')
				return
			}
		}
	}
	host.song = gamescript.AudioFile{name: name, volume: volume, pitch: pitch}
	host.apply_song_gain()
}

// Do not touch transport on slider changes, including while paused.
fn (mut host WmeBootHost) update_song_parameters(name string, volume int, pitch int) {
	if name == '' || host.song.name != name { return }
	if os.getenv('ONESHOT_AUDIO_TRACE') == '1' {
		eprintln('audio BGM parameters: ${name} volume=${volume} pitch=${pitch} state=${host.audio.state_str()}')
	}
	host.song = gamescript.AudioFile{name: name, volume: volume, pitch: pitch}
	host.audio.set_song_pitch(f32(pitch) / 100)
	host.apply_song_gain()
}

fn (host WmeBootHost) apply_song_gain() {
	gain := if host.music_effect_active { f32(0) } else {
		host.bgm_fade.gain(host.song.volume, host.bgm_percent)
	}
	host.audio.set_song_gain(gain)
}

fn (mut host WmeBootHost) fade_in_song(volume int, seconds f32) {
	// FmodManager.FadeInBGM changes CurrentSongVolume and the fade envelope,
	// without changing the source, playback position or pitch.
	host.song = gamescript.AudioFile{name: host.song.name, volume: volume, pitch: host.song.pitch}
	host.bgm_fade.start(0, f32(volume) / 100, int(seconds * 60))
	if os.getenv('ONESHOT_AUDIO_TRACE') == '1' {
		eprintln('audio BGM fade-in: ${host.song.name} volume=${volume} seconds=${seconds}')
	}
}

fn (mut host WmeBootHost) fade_song(seconds f32) {
	host.bgm_fade.start(host.bgm_fade.value, 0, int(seconds * 60))
	if host.bgm_fade.total <= 0 {
		host.audio.stop()
		host.song = gamescript.AudioFile{}
	}
}

fn (mut host WmeBootHost) tick_song_fade() {
	if host.bgm_fade.tick() {
		host.audio.stop()
		host.song = gamescript.AudioFile{}
	}
	// Original ME completion replaces the current envelope with 60 ticks 0 -> 1.
	if host.music_effect_active && !host.audio.jingle_playing() {
		host.music_effect_active = false
		if host.song.name != '' {
			host.bgm_fade.start(0, 1, 60)
		}
	}
	host.apply_song_gain()
}

fn (mut host WmeBootHost) play_sfx(name string, volume int, pitch int) ! {
	if !host.headless && name != '' {
		if os.getenv('ONESHOT_AUDIO_TRACE') == '1' {
			eprintln('audio SE: ${name} volume=${volume} pitch=${pitch} bgm=${host.song.name}')
		}
		host.audio.play_effect(os.join_path(host.wd, 'game/gamedata/sfx', name + '.wav'),
			volume * host.sfx_percent / 100, pitch) or { eprintln('audio: ${err}') }
	}
}

fn (mut host WmeBootHost) scan_sounds() ! {
	host.sounds = os.ls(os.join_path(host.wd, 'game/gamedata/sfx'))!.filter(it.contains('.wav'))
	host.sounds.sort()
	host.sound_index = 0
}

fn (mut host WmeBootHost) load_next_sound(name string) ! {
	host.audio.preload_boot_sound(os.join_path(host.wd, 'game/gamedata/sfx', name)) or {
		eprintln('optional audio preload ${name}: ${err}')
	}
	host.sound_index++
}

fn (mut host WmeBootHost) handle(command gamescript.BootCommand, mut boot gamescript.BootManager, mut session GameSession) ! {
	match command.kind {
		.load_sound_list {
			host.scan_sounds()!
		}
		.load_next_sound {
			host.load_next_sound(command.value)!
		}
		.load_next_texture {
			host.assets.load(command.value)!
			host.texture_index++
		}
		.load_remaining_assets {
			if host.sounds.len == 0 {
				host.scan_sounds()!
			}
			for host.sound_index < host.sounds.len {
				host.load_next_sound(host.sounds[host.sound_index])!
			}
			for host.texture_index < host.texture_queue.len {
				host.assets.load(host.texture_queue[host.texture_index])!
				host.texture_index++
			}
		}
		.select_language {
			host.locale.set_language(command.value)!
			boot.bios = load_bios(host.wd, command.value)!
			load_language_catalogs(host.wd, mut host.locale)!
			host.assets.configure_fonts(host.locale.current)!
			if !host.headless && !session.read_only_profile {
				session.write_profile_file(host.locale.save_request())!
			}
		}
		.init_desktop {
			if !host.restarting { session.init_desktop(host.wd, host.save_dir)! }
			host.bgm_percent = session.layout.bgm_volume
			host.sfx_percent = session.layout.sfx_volume
			session.twm_caps = linux_twm_capabilities(host)
			host.desktop_ready = true
		}
		.play_sound {
			host.play_sfx(command.value, 100, 100)!
		}
		.play_song {
			host.play_song(command.value, 100, 100)!
		}
		.fade_song {
			host.fade_song(command.value.f32())
		}
		.release_boot_assets {
			host.splash.close()
		}
		.shutdown {
			return error('WME boot requested shutdown')
		}
	}
}

fn (mut e Exporter) play_wme_boot(save_dir string, headless bool, mut session GameSession) ! {
	wd := e.fs.wd
	// Language selection may write before init_desktop runs.
	session.save_dir = save_dir
	session.load_controls(save_dir)
	e.input_mapping = session.controls_mapping
	meta := read_game_data[gamescript.LanguageMetaDatas](wd, gamescript.language_meta_datas_path)!
	saved := read_optional_game_file(os.join_path(save_dir, 'language.dat'))!
	mut host := WmeBootHost{
		wd:               wd
		save_dir:         save_dir
		headless:         headless
		window:           e.window
		gamepad_controls: e.native_controls.available
		assets:           GameAssets{
			wd:       wd
			renderer: e.renderer
		}
		audio:            openal.new_player(os.join_path(wd, 'game/gamedata/music'))
		texture_queue:    os.read_file(os.join_path(wd, 'game/gamedata/twm/system_tex_list.txt'))!.split_into_lines().map(it.trim_space()).filter(it != '')
	}
	defer {
		host.splash.close()
		if host.game_frame.texture != 0 {
			C.SDL_DestroyTexture(host.game_frame.texture)
		}
		if host.glitch_frame.texture != 0 { C.SDL_DestroyTexture(host.glitch_frame.texture) }
		if host.transition_frame.texture != 0 {
			C.SDL_DestroyTexture(host.transition_frame.texture)
		}
		if host.masked_transition_frame.texture != 0 { C.SDL_DestroyTexture(host.masked_transition_frame.texture) }
		if host.desktop_frame.texture != 0 {
			C.SDL_DestroyTexture(host.desktop_frame.texture)
		}
		host.assets.close()
		host.audio.close()
	}
	startup := read_startup_desktop(save_dir) or { gamescript.DesktopSaveData{} }
	session.layout.gamma = startup.gamma
	host.bgm_percent = startup.bgm_volume
	host.sfx_percent = startup.sfx_volume
	if !headless {
		e.play_walm_intro(os.join_path(wd, 'game/content/intro/walm'), mut host.audio, mut
			session.logical) or { eprintln('WALM intro: ${err}') }
		if e.quit {
			return
		}
	}
	host.locale.load_metadata(meta)
	host.locale.initialize(saved, '', os.getenv('LANG').replace('_', '-').all_before('.'))!
	load_language_catalogs(wd, mut host.locale)!
	host.assets.configure_fonts(host.locale.current)!
	languages := host.locale.languages.map(it.lang_code)
	mut boot := gamescript.BootManager{
		languages:        languages
		language_index:   languages.index(host.locale.current.lang_code)
		language_present: host.locale.was_setting_present
		bios:             load_bios(wd, host.locale.current.lang_code)!
	}
	mut clock := GameClock{}
	mut ticks := 0
	for !boot.complete() && !e.quit {
		session.master_save.tick()
		before := boot.step
		keys := if headless {
			FrameInput{
				confirm: boot.step == .language_select
			}
		} else {
			e.read_frame_input(false)
		}
		if e.quit {
			return
		}
		session.logical.tick(keys.logical_frame(false))
		commands := boot.tick(gamescript.BootInput{
			confirm:          session.logical.is_pressed(.ok)
			cancel:           session.logical.is_pressed(.cancel)
			click:            keys.pointer.clicked
			left:             session.logical.is_pressed(.left)
			right:            session.logical.is_pressed(.right)
			sound_count:      host.sounds.len
			next_sound:       host.sounds[host.sound_index] or { '' }
			next_texture:     host.texture_queue[host.texture_index] or { '' }
			all_assets_ready: host.sound_index == host.sounds.len
				&& host.texture_index == host.texture_queue.len
		})!
		for command in commands {
			host.handle(command, mut boot, mut session)!
		}
		if before != boot.step {
			println('wme: step=${boot.step}')
		}
		host.tick_song_fade()
		if !headless {
			if boot.show_os() {
				session.resize_desktop(e.desktop_canvas(session.layout)!)!
			}
			e.draw_wme_boot(boot, mut host, session)!
			e.draw_save_indicator(mut host.assets, session.master_save, if boot.step == .complete { 1 } else { 2 }) or { eprintln('save indicator: ${err}') }
			e.present()
			host.assets.trim_shaded()
			if ticks == 0 {
				driver := unsafe { cstring_to_vstring(C.SDL_GetCurrentVideoDriver()) }
				println('wme: first_frame driver=${driver}')
			}
			clock.wait()
		}
		ticks++
	}
	if !host.desktop_ready {
		if e.quit {
			return
		}
		return error('BootManager completed without initializing the desktop')
	}
	println('wme: boot_ticks=${ticks} sounds_loaded=${host.sound_index} textures_loaded=${host.texture_index}')
	session.locale = host.locale
	if headless {
		session.finish_headless_desktop()!
	}
	e.play_wme_desktop(mut host, mut session)!
}

fn (mut host WmeBootHost) play_bgs(file gamescript.AudioFile) {
	if os.getenv('ONESHOT_AUDIO_TRACE') == '1' {
		eprintln('audio BGS: ${file.name} volume=${file.volume} pitch=${file.pitch} bgm=${host.song.name}')
	}
	host.bgs_fade_left = 0
	host.bgs = file
	if host.headless { return }
	host.audio.stop_bgs()
	if file.name != '' {
		host.audio.play_bgs(os.join_path(host.wd, 'game/gamedata/sfx', file.name + '.wav'),
			file.volume * host.sfx_percent / 100, file.pitch) or { eprintln('BGS: ${err}') }
	}
}

fn (mut host WmeBootHost) fade_bgs(seconds f32) {
	// SoundManager clears saved current BGS immediately; the audible fade continues.
	if host.bgs.name == '' { return }
	host.bgs_fade_gain = f32(host.bgs.volume) / 100
	host.bgs = gamescript.AudioFile{
		volume: 100
		pitch:  0
	}
	host.bgs_fade_total = int(seconds * 60)
	host.bgs_fade_left = host.bgs_fade_total
	if host.bgs_fade_left <= 0 { host.audio.stop_bgs() }
}

fn (mut host WmeBootHost) tick_bgs_fade() {
	if host.bgs_fade_left <= 0 { return }
	host.bgs_fade_left--
	host.audio.set_bgs_gain(host.bgs_fade_gain * host.sfx_percent / 100 * host.bgs_fade_left / host.bgs_fade_total)
	if host.bgs_fade_left == 0 { host.audio.stop_bgs() }
}
