module gamescript

struct UiRandom {}

fn (mut r UiRandom) next_int(upper_exclusive int) int {
	return 0
}

fn (mut r UiRandom) next_unit() f32 {
	return 0
}

fn test_glitch_slices_and_manager() {
	mut rng := UiRandom{}
	mut g := new_glitch_effect(Vec2{20, 8}, 4, 1, 0, 6, mut rng) or { panic(err) }
	g.tick(mut rng)
	assert g.remaining == 6
	assert g.segments.len == 4
	assert g.segments[0].offset == 16
	slices := g.slices(Vec2{10, 20})
	assert slices.len == 8
	assert slices[0].source == Rect{16, 0, 4, 2}
	assert slices[1].position == Vec2{14, 20}
	for _ in 0 .. 6 {
		g.tick(mut rng)
	}
	assert g.slices(vec2_zero).len == 1
	mut m := GlitchEffectManager{}
	vibration := m.start(8, 1, true, true, mut rng) or { panic('no vibration') }
	assert vibration.frames == 8
	mut sum := 0
	for seg in m.segments {
		sum += seg.height
	}
	assert sum == 480
	for _ in 0 .. 8 {
		m.tick(mut rng)
	}
	assert !m.enabled()
	m.start(8, 1, false, true, mut rng) or { panic('no vibration') }
	assert !m.enabled()
}

fn test_bulb_and_border() {
	mut b := SpinningBulbIcon{}
	for _ in 0 .. 3 {
		b.tick()
	}
	assert b.source == Rect{48, 0, 48, 48}
	for _ in 0 .. 69 {
		b.tick()
	}
	assert b.frame_index == 0
	assert b.light_alpha(0) == 0
	mut border := FullscreenBorderManager{}
	border.load(BorderColorsData{
		map_colors: [BorderColorData{ maps: [1], color: color_black },
			BorderColorData{ maps: [2], color: color_white }]
	})
	border.tick(9)
	assert border.current.equals(color_black)
	for _ in 0 .. 60 {
		border.tick(2)
	}
	assert border.current.r == 127
	for _ in 0 .. 60 {
		border.tick(2)
	}
	assert border.current.equals(color_white)
	assert !border.shifting
	border.shift_instantly(1)
	assert border.current.equals(color_black)
}

fn test_icon_button_release_repeat_and_disabled() {
	mut b := IconButton{
		area:           Rect{0, 0, 16, 16}
		repeat_trigger: 2
		repeat_delay:   1
	}
	p := Vec2{5, 5}
	assert !b.tick(vec2_zero, PointerInput{ position: p, clicked: true, held: true }, true).activated
	assert b.tick(vec2_zero, PointerInput{ position: p }, true).activated
	b.tick(vec2_zero, PointerInput{ position: p, clicked: true, held: true }, true)
	for _ in 0 .. 2 {
		assert !b.tick(vec2_zero, PointerInput{ position: p, held: true }, true).activated
	}
	assert b.tick(vec2_zero, PointerInput{ position: p, held: true }, true).activated
	assert !b.tick(vec2_zero, PointerInput{ position: p }, true).activated
	b.disabled = true
	assert b.tick(vec2_zero, PointerInput{ position: p, clicked: true, held: true }, true).blocked
	assert !b.tick(vec2_zero, PointerInput{ position: p }, true).activated
	mut tb := TextButton{}
	tb.tick(vec2_zero, PointerInput{ position: p, clicked: true, held: true }, true)
	assert tb.tick(vec2_zero, PointerInput{ position: p }, true).activated
	wb := new_twm_window_button(.close, vec2_zero)
	assert wb.source() == Rect{32, 0, 16, 16}
}

fn test_chooser_wrapping() {
	mut c := new_chooser_control(vec2_zero, 100, [ChooserItem{'a', 'A'},
		ChooserItem{'b', 'B'}], 'a')
	assert (c.step(-1) or { panic('no choice') }).key == 'b'
	assert (c.step(1) or { panic('no choice') }).key == 'a'
	c.tick(vec2_zero, PointerInput{ position: Vec2{90, 5}, clicked: true, held: true }, true) or {}
	assert (c.tick(vec2_zero, PointerInput{ position: Vec2{90, 5} }, true) or { panic('no choice') }).key == 'b'
	c.set_items([]ChooserItem{}, '')
	if _ := c.step(1) { assert false
	 }
}

fn test_slider_drag_and_text_scroll() {
	mut s := new_slider_control('', 0, 100, vec2_zero, 116, false, false)
	s.tick(vec2_zero, PointerInput{ position: Vec2{4, 4}, clicked: true, held: true }, true)
	r := s.tick(vec2_zero, PointerInput{ position: Vec2{54, 4}, held: true }, true)
	assert r.changed
	assert r.value == 50
	mut b := new_twm_textbox(Rect{0, 0, 100, 80}, 12, 4) or { panic(err) }
	b.set_lines(['0', '1', '2', '3', '4', '5', '6', '7', '8'])
	assert b.visible_count() == 6
	assert b.slider.active
	b.tick(vec2_zero, PointerInput{ position: Vec2{10, 10}, scroll: -120 }, true)
	assert b.visible_lines()[0] == '1'
	assert b.visible_lines().len == 6
}

fn test_title_actions_and_help() {
	mut t := TitleScreenManager{}
	t.open(true, true)
	assert t.options().len == 4
	for _ in 0 .. 51 {
		t.tick(TitleInput{})
	}
	assert t.state == .open
	for _ in 0 .. 3 {
		t.tick(TitleInput{ down: true })
	}
	assert t.selected == 3
	assert t.tick(TitleInput{ confirm: true }) == [TitleAction.close_memory]
	for _ in 0 .. 50 {
		assert t.tick(TitleInput{}).len == 0
	}
	assert t.tick(TitleInput{}) == [TitleAction.memory]
	mut help := TitleScreenManager{}
	for _ in 0 .. 600 {
		help.tick(TitleInput{})
	}
	assert help.show_help
	for _ in 0 .. 59 {
		help.tick(TitleInput{})
	}
	assert help.help_alpha() == 180
}

fn test_language_manager_catalogs() {
	mut l := LanguageManager{}
	l.load_metadata(LanguageMetaDatas{
		languages: [LanguageMetaData{ lang_code: 'en' }, LanguageMetaData{ lang_code: 'ru' }]
	})
	l.initialize('', '', 'ru-RU') or { panic(err) }
	assert !l.was_setting_present
	assert l.current.lang_code == 'ru'
	assert l.files().len == 11
	assert l.save_request().data == 'ru'
	assert l.map_file(2).path == 'loc/ru/maps/eventstrs_map2.po'
	l.load_catalog(l.map_file(1), 'msgid "hi"\nmsgstr "привет"') or { panic(err) }
	l.load_catalog(l.map_file(2), 'msgid "bye"\nmsgstr "пока"') or { panic(err) }
	assert l.map_text(0, 'hi') == 'привет'
	assert l.map_text(0, 'bye') == 'пока'
	assert l.map_text(0, 'unknown') == 'unknown'
	assert default_language_code('', 'zh-TW') == 'zh_cht'
	l.set_language('en') or { panic(err) }
	assert l.map_text(0, 'hi') == 'hi'
}

fn test_main_menu_and_george() {
	mut m := MainMenu{}
	assert m.open().sound == 'menu_decision'
	for _ in 0 .. 6 {
		m.tick(MainMenuInput{})
	}
	assert m.state == .open
	locked := m.tick(MainMenuInput{ confirm: true })[0]
	assert locked.common_event == 4
	assert locked.sound == 'menu_buzzer'
	travel := m.tick(MainMenuInput{ confirm: true, fast_travel_unlocked: true })[0]
	assert travel.menu == 'fast_travel'
	assert travel.sound == 'menu_decision'
	m.index = 2
	settings := m.tick(MainMenuInput{ confirm: true })[0]
	assert settings.menu == 'settings'
	assert settings.sound == 'menu_decision'
	m.index = 0
	notes := m.tick(MainMenuInput{ right: true, confirm: true })[1]
	assert notes.common_event == 15
	// Original plays instruction1 through common event 15, not a second SE.
	assert notes.sound == ''
	assert m.state == .closing
	mut vars := new_variable_manager(false)
	mut g := GeorgeSelectMenu{}
	g.open(vars)
	for _ in 0 .. 6 {
		g.tick(MainMenuInput{}, mut vars)
	}
	assert g.index == 1
	for _ in 0 .. 8 {
		g.tick(MainMenuInput{ right: true }, mut vars)
	}
	assert g.index == 6
	g.tick(MainMenuInput{ confirm: true }, mut vars)
	assert vars.get_variable(47) == 6
	mut base := AbstractMenu{}
	base.fade(10, 10, true)
	assert base.background_color().a == 180
}

fn test_window_phases_and_scaling() {
	mut window := new_oneshot_window()
	mut saves := GameSaveManager{}
	assert window.frame_begin(false, true, false, mut saves).len == 0
	assert saves.play_time_frame_count == 0
	phases := window.frame_begin(false, false, false, mut saves)
	assert phases.len == 10
	assert phases[4] == .tilemap
	assert phases[7] == .event_runners
	assert saves.play_time_frame_count == 1
	assert window.close_action(false, false) == .common_event_35
	assert window.close_action(false, true) == .cutscene_modal
	assert (game_fullscreen_rect(Vec2{1920, 1080}, .integer) or { panic(err) }) == Rect{320, 60, 1280, 960}
	assert (game_fullscreen_rect(Vec2{1920, 1080}, .smooth) or { panic(err) }) == Rect{240, 0, 1440, 1080}
	assert window.draw_phases(true, true) == [GameDrawPhase.title, .menus, .glitch]
}

fn test_menu_transition_and_desktop() {
	mut m := MenuManager{}
	assert m.show(.inventory)[0].operation == .open
	m.settle(false, false, false, false, false, false)
	assert m.current or { panic('no menu') } == .inventory
	assert m.show(.main).len == 2
	assert m.updates().len == 2
	m.settle(false, false, false, false, false, false)
	assert m.current or { panic('no menu') } == .main
	mut d := TWMDesktopManager{
		grid_size: Vec2{2, 2}
		icons:     {
			'a': Vec2{0, 0}
			'b': Vec2{1, 0}
		}
	}
	d.load_wallpaper_metadata(WallpaperMetadata{
		wallpapers: [WallpaperInfoSaveData{ image_file: 'default' },
			WallpaperInfoSaveData{ image_file: 'other' }]
	})
	assert d.set_wallpaper('default', Vec2{320, 240})
	d.override_wallpaper(WallpaperInfo{
		data: WallpaperInfoSaveData{
			image_file: 'other'
		}
	})
	assert d.overridden()
	assert d.current_wallpaper().data.image_file == 'default'
	d.restore_wallpaper()
	assert !d.overridden()
	assert d.move_icon('a', Vec2{1, 0})
	assert d.icons['b'] == Vec2{0, 0}
	mut data := DesktopSaveData{}
	d.layout(mut data)
	assert data.icon_positions['a'] == Vec2{1, 0}
}
