module gamescript

import json

fn test_inventory_combinations_and_scroll() {
	mut data := []ItemData{}
	for id in 1 .. 21 {
		data << ItemData{
			id:   id
			name: 'item ${id}'
		}
	}
	mut m := new_item_manager(data)
	mut vars := new_variable_manager(false)
	assert m.set_item(3, true)
	assert m.set_item(4, true)
	assert !m.set_item(81, true)
	m.open()
	for _ in 0 .. 6 {
		m.update(InventoryInput{}, mut vars)
	}
	assert m.state == .open
	assert m.opacity == 255
	assert m.current_item == 3
	assert m.update(InventoryInput{ confirm: true }, mut vars).sounds == [
		'menu_decision',
	]
	assert vars.get_variable(1) == 3
	a := m.update(InventoryInput{ right: true, confirm: true }, mut vars)
	assert a.common_event == 1
	assert vars.get_variable(1) == 0
	assert vars.get_variable(2) == 5
	assert m.combo_selection.equals(Vec2{3, 4})
	assert item_combination(4, 3) == 5
	assert item_combination(44, 69) == 79
	assert item_combination(1, 12) == 102
	assert item_combination(2, 3) == 0
	for id in 1 .. 21 {
		m.set_item(id, true)
	}
	for _ in 0 .. 7 {
		m.update(InventoryInput{ down: true }, mut vars)
	}
	assert m.first_index > 0
	assert m.visible_slots(0).len <= 12
	m.set_item(54, true)
	m.set_item(79, true)
	m.set_item(80, true)
	m.lose_all_items()
	assert m.displayed == [54, 79, 80]
	m.close()
	for _ in 0 .. 6 {
		m.update(InventoryInput{}, mut vars)
	}
	assert m.state == .closed
	assert m.displayed.len == 0
}

fn test_picture_motion_and_save() {
	mut m := PictureManager{}
	m.show(PictureSaveData{
		id:            7
		name:          'b'
		pos:           Vec2{100, 100}
		x_scale:       1
		y_scale:       2
		opacity:       200
		is_pos_center: true
	}, Vec2{20, 40})
	m.show(PictureSaveData{ id: 1, name: 'a', opacity: 255, x_scale: 1, y_scale: 1 }, Vec2{10, 10})
	assert m.take_cg_requests() == ['b', 'a']
	assert m.draw_states()[0].id == 1
	assert m.draw_states()[1].sprite.position.equals(Vec2{90, 80})
	m.move(7, 4, PictureSaveData{ pos: Vec2{120, 140}, x_scale: 2, y_scale: 4, opacity: 100 })
	m.shift_tone(7, GameTone{100, -100, 0}, 4)
	m.update()
	m.update()
	assert m.pictures[7].data.pos.equals(Vec2{110, 120})
	assert m.pictures[7].data.opacity == 150
	assert m.pictures[7].tone.equals(GameTone{50, -50, 0})
	m.update()
	m.update()
	assert m.pictures[7].data.x_scale == 2
	assert m.pictures[7].data.y_scale == 4
	assert m.pictures[7].tone.equals(GameTone{100, -100, 0})
	snapshot := m.save_data()
	assert snapshot.map(it.id) == [1, 7]
	m.erase(1)
	assert m.pictures.len == 1
	m.load_data(snapshot, {
		'a': Vec2{10, 10}
		'b': Vec2{20, 40}
	}) or { panic(err) }
	assert m.pictures.len == 2
	assert m.pictures[7].tone.equals(tone_zero)
}

fn test_unlock_collections_and_files() {
	mut m := UnlockManager{
		known_profiles:     ['niko', 'george1', 'george2']
		known_achievements: ['FRIEND', 'COLOR', 'EVERYTHING']
		known_themes:       ['purple', 'red']
	}
	assert m.unlock(.profile, 'niko')
	assert !m.unlock(.profile, 'niko')
	assert !m.unlock(.profile, 'unknown')
	assert !m.is_unlocked(.achievement, 'FRIEND')
	assert m.unlock(.profile, 'george2')
	assert m.is_unlocked(.achievement, 'FRIEND')
	assert m.unlock(.theme, 'red')
	assert m.is_unlocked(.achievement, 'COLOR')
	assert m.is_unlocked(.achievement, 'EVERYTHING')
	notices := m.take_notices()
	assert notices[0].first
	assert !notices[1].first
	mut fs := TWMFilesystem{}
	fs.create_default_files()
	for n in notices {
		apply_unlock_filesystem(n, mut fs) or { panic(err) }
	}
	assert fs.file_type_exists(.contacts)
	assert fs.file_type_exists(.achievement)
	assert fs.file_exists(folder_themes + 'red')
	assert m.flag_context(FlagContext{}).themes == ['purple', 'red']
}

fn test_toast_queue() {
	mut m := ToastManager{}
	m.add('profile_toasts/niko', 'Niko\nUnlocked')
	m.add('', 'Second')
	assert m.count() == 2
	m.update()
	assert m.active.len == 1
	assert m.active[0].timer == 200
	assert m.draw_states(Vec2{640, 480})[0].bounds.x == 456
	for _ in 0 .. 10 {
		m.update()
	}
	assert m.active.len == 1
	m.update()
	assert m.active.len == 2
	for _ in 0 .. 189 {
		m.update()
	}
	assert m.active.len == 1
	for _ in 0 .. 11 {
		m.update()
	}
	assert m.count() == 0
}

fn test_window_manager_z_order() {
	mut m := WindowManager{
		screen:   Vec2{640, 480}
		capacity: 2
	}
	w := TWMWindow{
		content_size: Vec2{100, 100}
	}
	a := m.add_window(.photo, 'a', w) or { panic(err) }
	b := m.add_window(.photo, 'b', w) or { panic(err) }
	assert m.focused_id() == b
	assert m.windows[0].window.position.x == m.windows[1].window.position.x + 13
	assert m.add_window(.photo, 'a', w) or { panic(err) } == a
	assert m.focused_id() == a
	if _ := m.add_window(.journal, 'j', w) { assert false
	 }
	m.taskbar_select(a)
	assert m.focused_id() == b
	m.minimize_all()
	assert m.focused_id() == -1
	assert m.unminimize_enabled()
	m.minimize_all()
	assert m.focused_id() == b
	assert m.windows[m.index(a)].window.minimized
	m.request_close(b)
	m.tick()
	assert m.windows.len == 1
	m.timer_active = true
	m.tick()
	assert m.playthrough_timer == 1
	m.reset_timer()
	assert m.playthrough_timer == 0
}

fn test_desktop_filesystem_save_roundtrip() {
	mut m := UnlockManager{}
	mut d := DesktopSaveData{
		current_wallpaper: 'default'
		current_theme:     'purple'
		icon_positions:    {
			'oneshot': Vec2{1, 2}
		}
	}
	m.populate_desktop(mut d)
	mut fs := TWMFilesystem{}
	fs.create_default_files()
	fs.create_oneshot_file() or { panic(err) }
	mut writer := FilesystemSaveManager{}
	writer.write_fs(fs.get_save_data())
	writer.write_desktop(d)
	writes := writer.take_writes()
	assert writes.len == 2
	assert writes[0].file_name == 'fs.dat'
	assert writes[0].data.contains('"program":0')
	decoded := decode_filesystem_save(writes[0].data) or { panic(err) }
	assert decoded.files[0].program == .oneshot
	desktop := decode_desktop_save(writes[1].data) or { panic(err) }
	assert desktop.icon_positions['oneshot'].equals(Vec2{1, 2})
	assert desktop.gamma == 100
	assert desktop.unlocked_themes == ['purple']
	assert desktop.resolution(false, Vec2{}).equals(Vec2{1280, 720})
	assert writer.take_writes().len == 0
	if _ := decode_desktop_save('{"currentTheme":"purple","currentWallpaper":"default","Gamma":151}') { assert false
	 }
}

fn test_game_save_manager() {
	mut w := GameWorld{}
	mut m := GameSaveManager{
		player_name:           'Niko'
		play_time_frame_count: 123
	}
	w.flags.set_flag(152)
	w.variables.set_variable(78, 42)
	w.variables.set_variable(3, 99)
	p := m.permanent_data(w)
	assert p.perma_flag_data[0] == 2
	assert p.perma_var_data[2] == 42
	w.kill_permanent_flags()
	assert !w.flags.is_flag_set(152, w.flag_context)
	m.apply_permanent(mut w, p) or { panic(err) }
	assert w.flags.is_flag_set(152, w.flag_context)
	assert w.variables.get_variable(78) == 42
	assert w.variables.get_variable(3) == 99
	mut items := new_item_manager([ItemData{ id: 3 }])
	items.set_item(3, true)
	mut pictures := PictureManager{}
	pictures.show(PictureSaveData{ id: 1, name: 'a', opacity: 255 }, Vec2{8, 8})
	snapshot := m.snapshot(w, pictures, items, TileMapSaveData{ current_map: 5 }, SoundSaveData{}, [
		FollowerType.rue,
	])
	writes := m.make_write_requests(w, snapshot) or { panic(err) }
	assert writes.map(it.file_name) == ['save.dat', 'p-settings.dat', 'settings.conf']
	assert json.decode(PermaSaveData, writes[1].data) or { panic(err) }.player_name == 'Niko'
	decoded := decode_save_data(writes[0].data) or { panic(err) }
	mut target := GameWorld{}
	mut target_items := ItemManager{}
	mut target_pictures := PictureManager{}
	plan := m.apply_save(mut target, mut target_pictures, mut target_items, decoded, {
		'a': Vec2{8, 8}
	}, false) or { panic(err) }
	assert plan.tile_map.current_map == 5
	assert plan.common_event == 42
	assert plan.followers == [.rue]
	assert target_items.has_item(3)
	assert target.items[3]
	assert target.variables.get_variable(3) == 99
	assert target.frame_count == 123
	ensure_virtual_save_file(mut target.filesystem) or { panic(err) }
	assert save_should_exist(target.filesystem, true)
	assert !save_should_exist(target.filesystem, false)
}

struct FixedTextMetrics {}

fn (_ FixedTextMetrics) glyph_width(_ rune) int {
	return 8
}

fn test_text_box_markup_and_pause() {
	mut vars := new_variable_manager(false)
	vars.set_variable(3, 42)
	ctx := TextContext{
		player_name:  'Player'
		player_sheet: 'niko_gasmask'
	}
	metrics := FixedTextMetrics{}
	mut b := new_text_box(.gold_border, .down)
	b.feed('@Niko Привет \\p \\v[3]\\c[1]!', ctx, vars)
	assert b.portrait == 'niko_gasmask'
	for _ in 0 .. 6 {
		b.tick(TextBoxInput{}, ctx, metrics, mut vars)
	}
	assert b.state == .opened
	b.tick(TextBoxInput{ confirm: true }, ctx, metrics, mut vars)
	assert b.lines == ['Привет Player 42!']
	assert b.glyphs.last().color.equals(text_color(1))
	b.clear_text()
	b.feed('A\\.B\\>C', ctx, vars)
	b.roll_all(ctx, metrics, false)
	assert b.lines == ['A']
	assert b.pause == 10
	for _ in 0 .. 10 {
		b.tick(TextBoxInput{ confirm: true }, ctx, metrics, mut vars)
	}
	assert b.lines == ['AB']
	assert b.forced_nod
	b.tick(TextBoxInput{ confirm: true }, ctx, metrics, mut vars)
	assert !b.forced_nod
	b.tick(TextBoxInput{ confirm: true }, ctx, metrics, mut vars)
	assert b.lines == ['ABC']
}

fn test_text_box_choice_and_number() {
	mut vars := new_variable_manager(false)
	metrics := FixedTextMetrics{}
	ctx := TextContext{}
	mut b := new_text_box(.gold_border, .up)
	b.state = .opened
	b.set_choices(['Yes', 'No'], 2, ctx, vars, metrics)
	assert b.lines == ['Yes', 'No']
	b.tick(TextBoxInput{ up: true }, ctx, metrics, mut vars)
	assert b.choice_index == 1
	a := b.tick(TextBoxInput{ confirm: true }, ctx, metrics, mut vars)
	assert a.choice or { -1 } == 1
	assert b.state == .closing
	b.clear_text()
	b.state = .opened
	vars.set_variable(4, 19)
	b.setup_number(4, 2, vars) or { panic(err) }
	b.tick(TextBoxInput{ right: true, up: true }, ctx, metrics, mut vars)
	assert b.digits == [1, 0]
	a2 := b.tick(TextBoxInput{ confirm: true }, ctx, metrics, mut vars)
	assert a2.number or { -1 } == 10
	assert vars.get_variable(4) == 10
}

fn test_systems_bridge() {
	mut w := GameWorld{}
	mut inventory := ItemManager{}
	w.items[3] = true
	inventory.sync_from_world(w)
	assert inventory.has_item(3)
	assert inventory.set_world_item(mut w, 3, false)
	assert !w.items[3]
	mut unlocks := UnlockManager{
		known_themes: ['purple', 'red']
	}
	assert unlocks.handle_effect(GameEffect{ kind: 'unlock_theme', args: ['red'] }) or {
		panic(err)
	}
	assert unlocks.is_unlocked(.theme, 'red')
	assert !(unlocks.handle_effect(GameEffect{ kind: 'audio' }) or { panic(err) })
}
