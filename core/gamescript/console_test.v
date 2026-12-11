module gamescript

struct ConsoleTestMetrics {}

fn (_ ConsoleTestMetrics) line_width(text string, _small bool, _glyphs bool) int {
	return text.runes().len * 8
}

fn test_cursor_click_and_stick() {
	mut m := MouseCursorManager{
		position: Vec2{10, 10}
	}
	m.set_state(.clickable)
	s := m.tick(CursorInput{
		stick:       Vec2{101, -1}
		pressed:     true
		held:        true
		screen_size: Vec2{640, 480}
	})
	assert s == ['twm_mouse_click']
	assert m.position == Vec2{12, 11}
	assert m.offset == Vec2{-3, 0}
	assert m.frame_rect.x == 16
	assert m.state == .normal
	assert m.layers(false).len == 2
	for _ in 0 .. 19 {
		m.set_state(.clickable)
		m.tick(CursorInput{ held: true, screen_size: Vec2{640, 480} })
	}
	assert m.frame_index == 1
	assert m.frame_rect.x == 32
	assert m.tick(CursorInput{ stick: Vec2{-99999, 99999}, screen_size: Vec2{640, 480} }) == [
		'twm_mouse_unclick',
	]
	assert m.position == Vec2{}
	assert m.layers(true).len == 0
}

fn test_special_box_timing_and_variables() {
	mut b := new_special_box(.ending)
	mut vars := new_variable_manager(false)
	vars.set_variable(3, 42)
	b.feed('Hello \\p\\n\\c[1]\\v[3]', 'Niko', vars, ConsoleTestMetrics{})
	assert b.lines == ['Hello Niko', '\\c[1]42']
	assert b.line_widths == [80, 16]
	for _ in 0 .. 13 {
		b.tick(SpecialBoxInput{})
	}
	assert b.state == .opened
	assert b.alpha == 1
	b.tick(SpecialBoxInput{ confirm: true })
	assert b.state == .closing
	for _ in 0 .. 13 {
		b.tick(SpecialBoxInput{})
	}
	assert b.is_finished()
	assert b.alpha == 0
	mut doc := new_special_box(.document)
	assert doc.open() == 'page'
	doc.lines = []string{len: 13, init: index.str()}
	for _ in 0 .. 10 {
		doc.tick(SpecialBoxInput{})
	}
	for _ in 0 .. 10 {
		doc.tick(SpecialBoxInput{ down: true })
	}
	assert doc.start_line == 2
	assert doc.visible_document_lines().len == 11
	assert doc.visible_document_lines()[0] == '2'
	doc.tick(SpecialBoxInput{ up: true })
	assert doc.start_line == 1
}

fn test_credits_and_tutorial() {
	mut b := new_special_box(.credits)
	b.feed('\\hTitle\\n\\lName\\rRole\\n', '', VariableManager{}, ConsoleTestMetrics{})
	assert b.credits.len == 3
	assert b.credits[0].header
	assert b.credits[1].left == 'Name'
	assert b.credits[1].right == 'Role'
	assert b.credits[2].header
	assert b.credit_top() == 90
	for _ in 0 .. 51 {
		b.tick(SpecialBoxInput{})
	}
	for _ in 0 .. 150 {
		b.tick(SpecialBoxInput{ confirm: true })
	}
	assert b.state == .opened
	b.tick(SpecialBoxInput{})
	assert b.state == .closing
	mut t := new_special_box(.tutorial)
	t.right_aligned = true
	t.feed('Title\\n@MOVE', '', VariableManager{}, ConsoleTestMetrics{})
	assert t.tutorial_line_height('ja') == 15
	assert t.tutorial_line_position(1, 'en', true) or { panic(err) } == Vec2{276, 35}
	t.right_aligned = false
	assert t.tutorial_line_height('ja') == 17
}

fn test_collectible_and_credits_entity() {
	ev := Event{
		id:    1
		pages: [EventPage{
			graphic: EventGraphic{
				direction: 2
			}
		}, EventPage{}, EventPage{
			condition: EventCondition{
				switch1_valid: true
				switch1_id:    469
			}
		}]
	}
	mut c := new_collectible(ev)
	assert c.theme_id == 'rainbow'
	c.entity.state.pos = Vec2{256 * 100, 256 * 80}
	assert c.hit_rect(Vec2{10, 10}) == Rect{78, 60, 24, 20}
	assert c.tick_hover(CollectibleInput{
		camera:             Vec2{10, 10}
		mouse:              Vec2{92, 96}
		can_mouse_interact: true
		clicked:            true
	}) or { panic(err) }
	assert c.entity.state.current_page_index == 0
	assert !(c.tick_hover(CollectibleInput{
		camera:             Vec2{10, 10}
		mouse:              Vec2{92, 96}
		can_mouse_interact: true
		in_script:          true
		clicked:            true
	}) or { panic(err) })
	mut e := new_credits_text_entity(Event{ pages: [EventPage{}] }, true, 1)
	e.entity.commands = [EventCommand{ code: 101, parameters: ['credits'] }]
	e.entity.state.pos = Vec2{256 * 100, 256 * 80}
	e.read_active_page()
	assert e.text == 'credits'
	assert e.entity.event.pages[0].always_on_bottom
	assert e.draw_position(Vec2{}) or { panic('missing credit') } == Vec2{200, 166}
	assert e.texture_size(50) == Vec2{54, 32}
}

fn test_fast_travel_navigation_and_transition() {
	mut mgr := FastTravelManager{}
	mgr.unlock_location(FastTravelLocation{
		zone:      .blue
		map_id:    1
		tile_pos:  Vec2{1, 2}
		direction: .down
	})
	mgr.unlock_location(FastTravelLocation{
		zone:      .blue
		map_id:    2
		tile_pos:  Vec2{4, 5}
		direction: .up
	})
	mgr.minimap_zones.zones['Blue'] = [
		MinimapInfo{
			map_id:     1
			warp_point: Vec2{20, 20}
		},
		MinimapInfo{
			map_id:     2
			warp_point: Vec2{40, 20}
		},
	]
	mgr.minimap_nodes.zones['Blue'] = {
		'1': [MinimapEdge{ id: 2, direction: .right }, MinimapEdge{ id: 3, direction: .left }]
		'2': [MinimapEdge{ id: 1, direction: .left }]
	}
	mut m := FastTravelMenu{}
	m.open(mgr, 1, {}) or { panic(err) }
	assert m.current_edges.len == 1
	assert m.cursor == Vec2{20, 20}
	for _ in 0 .. 13 {
		m.tick(FastTravelMenuInput{})
	}
	assert m.state == .open
	assert m.tick(FastTravelMenuInput{ right: true }).sound == 'menu_cursor'
	assert m.current_option == 2
	for _ in 0 .. 19 {
		m.tick(FastTravelMenuInput{})
	}
	assert m.cursor == Vec2{40, 20}
	assert m.arrows().len == 1
	assert m.tick(FastTravelMenuInput{ confirm: true }).sound == 'menu_decision'
	for _ in 0 .. 12 {
		m.tick(FastTravelMenuInput{})
	}
	assert m.tick(FastTravelMenuInput{}).fade_to_black
	for _ in 0 .. 29 {
		m.tick(FastTravelMenuInput{})
	}
	action := m.tick(FastTravelMenuInput{})
	assert action.fade_from_black
	target := action.transfer or { panic('missing transfer') }
	assert target.map_id == 2
	for _ in 0 .. 30 {
		m.tick(FastTravelMenuInput{})
	}
	assert m.state == .closed
}

fn test_boot_bios_and_skip_handshake() {
	mut b := BootManager{
		step:       .console_text
		src_text:   'Привет @SOUNDS \n@WAIT 0.5 fin'
		text_delay: 0
	}
	b.tick(BootInput{ sound_count: 7 }) or { panic(err) }
	assert b.lines == ['Привет 7', '']
	assert b.text_delay == 12
	for _ in 0 .. 12 {
		b.tick(BootInput{}) or { panic(err) }
	}
	assert b.text_delay == 30
	for _ in 0 .. 30 {
		b.tick(BootInput{}) or { panic(err) }
	}
	assert b.lines[1] == 'fin'
	actions := b.tick(BootInput{ confirm: true }) or { panic(err) }
	assert actions.len == 2
	assert actions[1].kind == .load_remaining_assets
	assert b.skipping_console
	b.tick(BootInput{}) or { panic(err) }
	assert b.step == .console_text
	b.tick(BootInput{ all_assets_ready: true }) or { panic(err) }
	assert b.step == .break_before_big_logo
	assert !b.force_boot_screen_size()
	actions2 := b.tick(BootInput{ confirm: true }) or { panic(err) }
	assert actions2[1].kind == .init_desktop
	mut sounds := 0
	for _ in 0 .. 60 {
		for a in b.tick(BootInput{}) or { panic(err) } {
			if a.kind == .play_sound { sounds++ }
		}
	}
	assert sounds == 1
	assert b.step == .big_logo_after_sound
	b.tick(BootInput{ confirm: true }) or { panic(err) }
	assert b.show_os()
	for _ in 0 .. 120 {
		b.tick(BootInput{}) or { panic(err) }
	}
	assert b.complete()
}

fn test_boot_language_and_full_sequence() {
	mut b := BootManager{
		languages: ['en', 'ru']
		bios:      ['a', 'b', 'c']
	}
	mut language := ''
	mut initialized := 0
	for _ in 0 .. 3000 {
		if b.complete() { break
		 }
		input := if b.step == .language_select && b.language_index == 0 {
			BootInput{
				right: true
			}
		} else if b.step == .language_select {
			BootInput{
				confirm: true
			}
		} else {
			BootInput{}
		}
		for a in b.tick(input) or { panic(err) } {
			if a.kind == .select_language { language = a.value }
			if a.kind == .init_desktop { initialized++ }
		}
	}
	assert b.complete()
	assert language == 'ru'
	assert initialized == 1
	assert b.lines.len > 0
}

fn test_logical_input_and_mapping() {
	mut s := LogicalInput{
		automash_enabled: true
	}
	s.tick(LogicalInputFrame{
		buttons:      [.ok, .mash_text]
		move_stick:   Vec2{90, 0}
		gamepad_used: true
	})
	assert s.is_pressed(.ok)
	assert s.is_held(.right)
	assert s.automashing()
	assert s.glyph_mode == .gamepad
	assert s.move_stick == Vec2{100, 0}
	for _ in 0 .. 3 {
		s.tick(LogicalInputFrame{ buttons: [.ok] })
	}
	assert !s.is_pressed(.ok)
	assert s.auto_trigger(.ok, 4, 2)
	s.tick(LogicalInputFrame{
		buttons:       [.ok, .mouse_button]
		suppress_game: true
		boot_complete: true
	})
	assert !s.is_held(.ok)
	assert s.is_pressed(.mouse_button)
	assert apply_stick_deadzone(Vec2{5, 5}, 10, 90) == Vec2{}
	mut m := default_input_mapping()
	assert m.validate()
	r := m.portable_save_request() or { panic(err) }
	assert r.file_name == 'input_mapping_v.json'
	m2 := decode_portable_input_mapping(r.data) or { panic(err) }
	assert m2.gamepad['move_mouse'] == 'right_stick'
	m.mouse_speed = 9
	assert !m.validate()
}

fn test_name_input_console_keyboard() {
	mut m := new_name_input_menu('ru')
	assert m.width == 18
	assert m.letters.len == 90
	assert m.letters[9] == 'А'
	assert m.switch_label() == 'name_input_lower'
	m.open('Нико', false)
	mut s := LogicalInput{}
	for _ in 0 .. 9 {
		m.tick(s)
	}
	assert m.state == .open
	m.cursor = Vec2{9, 0}
	s.tick(LogicalInputFrame{ buttons: [.ok] })
	m.tick(s)
	assert m.value == 'НикоА'
	s.tick(LogicalInputFrame{ buttons: [.cancel] })
	m.tick(s)
	assert m.value == 'Нико'
	m.cursor = Vec2{0, 5}
	s.tick(LogicalInputFrame{ buttons: [.ok] })
	m.tick(s)
	assert m.layout == .ru_lower
	assert m.letters[9] == 'а'
	s.tick(LogicalInputFrame{ buttons: [.right] })
	m.tick(s)
	s.tick(LogicalInputFrame{ buttons: [.ok] })
	action := m.tick(s)
	assert action.submitted
	assert !action.password
	assert action.value == 'Нико'
	assert m.state == .closing
	mut j := new_name_input_menu('ja')
	j.open('ignored', true)
	assert j.value == ''
	assert j.switch_label() == 'name_input_hiragana'
	assert name_keyboard_letters(.katakana).len == 90
}

fn test_boot_normal_load_queues() {
	mut b := BootManager{
		step:       .console_text
		src_text:   '@SCANSOUNDS @SOUNDS '
		text_delay: 0
		bios:       ['', 'B', 'C']
	}
	assert (b.tick(BootInput{}) or { panic(err) })[0].kind == .load_sound_list
	b.tick(BootInput{ sound_count: 2 }) or { panic(err) }
	assert b.lines == ['2']
	b.tick(BootInput{}) or { panic(err) }
	assert b.step == .console_load_sounds
	assert (b.tick(BootInput{ next_sound: 'sfx' }) or { panic(err) })[0].kind == .load_next_sound
	assert b.lines == ['sfx']
	b.tick(BootInput{}) or { panic(err) }
	assert b.step == .console_text2
	b.tick(BootInput{}) or { panic(err) }
	b.tick(BootInput{}) or { panic(err) }
	assert b.step == .console_load_textures
	b.tick(BootInput{ next_texture: 'the_world_machine/logo' }) or { panic(err) }
	assert (b.tick(BootInput{ next_texture: 'the_world_machine/logo' }) or { panic(err) })[0].kind == .load_next_texture
	assert b.lines == ['logo.xnb']
	b.tick(BootInput{}) or { panic(err) }
	b.tick(BootInput{}) or { panic(err) }
	assert b.step == .console_text3
}

fn test_special_wrap_unicode() {
	assert wrap_special_text('абвгд е', 24, true, ConsoleTestMetrics{}) == [
		'абв',
		'гд',
		'е',
	]
	assert wrap_special_text('one two', 24, false, ConsoleTestMetrics{}) == ['one', 'two']
	assert wrap_special_text('a\n\nb', 24, true, ConsoleTestMetrics{}) == ['a', '', 'b']
}
