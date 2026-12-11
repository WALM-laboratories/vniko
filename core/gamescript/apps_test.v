module gamescript

struct AppsRandom {}

fn (mut r AppsRandom) next_int(upper_exclusive int) int {
	return 0
}

fn (mut r AppsRandom) next_unit() f32 {
	return 0
}

struct AppsMetrics {}

fn (m AppsMetrics) glyph_width(c rune) int {
	return 8
}

fn test_contacts_collection() {
	catalog := [
		CharProfileInfo{
			unlock_id:     'a'
			facepics:      ['1', '2']
			walksprite_id: 'niko'
		},
		CharProfileInfo{
			unlock_id: 'b'
		},
	]
	mut c := new_contacts_window(catalog, ['b', 'a'])
	assert c.profiles[0].unlock_id == 'a'
	assert c.face_asset() == 'facepics/1'
	c.next_face()
	assert c.face_asset() == 'facepics/2'
	for _ in 0 .. 12 {
		c.tick_animation()
	}
	assert c.walk_sprites(Vec2{64, 64})[0].source == Rect{16, 0, 16, 16}
	assert c.select(1)
	assert c.face_asset() == ''
	c.update_profiles(catalog, ['a', 'b'])
	assert c.index == 1
}

fn test_gallery_collection_and_metrics() {
	catalog := [
		GalleryInfo{
			image_id:          'b'
			display_name:      'CG'
			display_order:     10
			additional_layers: ['x', 'y']
		},
		GalleryInfo{
			image_id:      'a'
			display_name:  'CG'
			display_order: 0
		},
	]
	mut g := new_gallery_window(catalog, ['b', 'a'], false)
	assert g.images.len == 3
	assert g.images[0].image_id == 'a'
	assert g.images[2].additional_layers == ['y']
	g.configure(Vec2{640, 480}, Vec2{640, 480}) or { panic(err) }
	assert g.horizontal.max == 320
	assert g.vertical.max == 240
	assert g.window.content_size == Vec2{336, 280}
	g.window.position = Vec2{10, 20}
	g.toggle_fullscreen(Vec2{640, 480}, Vec2{640, 480}) or { panic(err) }
	assert g.window.maximized
	assert g.window.position == Vec2{}
	g.toggle_fullscreen(Vec2{640, 480}, Vec2{640, 480}) or { panic(err) }
	assert g.window.position == Vec2{10, 20}
}

fn test_jukebox_audio_and_frames() {
	mut rng := AppsRandom{}
	catalog := [
		MusicPlayerTrack{
			track_id:      'b'
			track_number:  2
			default_speed: 100
		},
		MusicPlayerTrack{
			track_id:      'a'
			track_number:  1
			default_speed: 100
		},
		MusicPlayerTrack{
			track_id:      'MyBurdenIsLight'
			default_speed: 100
		},
	]
	mut j := new_jukebox_window(catalog, ['b', 'a'], '', false)
	assert j.selected == 'a'
	j.toggle_play(mut rng)
	assert j.playing
	assert j.take_audio()[0].track == 'a'
	for _ in 0 .. 30 {
		j.tick(mut rng) or { panic(err) }
	}
	assert j.gram_frame() == 2
	assert j.notes.notes.len == 1
	j.toggle_play(mut rng)
	assert j.paused
	assert j.take_audio()[0].action == .pause
	j.select('b')
	req := j.take_audio()
	assert req.len == 2
	assert req[0].track == 'b'
	assert req[1].action == .pause
	j.toggle_play(mut rng)
	assert j.take_audio()[0].action == .resume
	j.stop()
	assert !j.playing
	mut glitch := new_jukebox_window(catalog, ['a'], '', true)
	glitch.toggle_play(mut rng)
	assert glitch.take_audio()[0].track == 'MyBurdenIsDead'
}

fn test_document_markup() {
	mut rng := AppsRandom{}
	mut d := new_document_window('name', 'document', '{CODE}\n[a] \\[x\\]', '1234', AppsMetrics{}, [
		`z`,
	], mut rng)
	assert d.lines[0].text() == '1234'
	assert d.lines[1].letters[0].glitched
	assert d.lines[1].text() == 'z [x]'
	d.tick([`z`], mut rng)
	assert d.visible_lines().len == 2
	assert document_resource_id('credits') == 'credits_pc'
}

fn test_master_save_backup_plan() {
	mut m := MasterSaveManager{}
	r := new_save_request('save.dat', 'new', true)
	m.enqueue(r)
	assert m.is_writing()
	assert (m.begin_next() or { panic('missing request') }).data == 'new'
	assert m.begin_next() == none
	m.acknowledge(false)
	assert m.pending.len == 1
	_ = m.begin_next()
	m.acknowledge(true)
	assert !m.is_writing()
	m.tick()
	assert m.alpha == 255
	ops := save_write_plan(r, false, ['backups/save_backup_1.dat', 'backups/save_backup_2.dat'])
	assert ops.len == 4
	assert ops[2].destination == 'backups/save_backup_2.dat'
	assert save_write_plan(r, true, []).len == 1
	plan := save_recovery_plan('save.dat', {
		'save.dat':                  'bad'
		'backups/save_backup_2.dat': 'good'
	}, {
		'backups/save_backup_2.dat': true
	})
	assert plan.data == 'good'
	assert plan.operations.len == 2
	assert plan.operations[0].destination == 'save_corrupt.dat'
	assert plan.operations[1].destination == 'save.dat'
	assert save_recovery_plan('save.dat', {}, {}).use_default
}

fn test_app_selection_modals() {
	l := new_language_select_modal(['select'], [
		ChooserItem{ key: 'ru', name: 'Russian' },
	], 'ru')
	assert (l.selected_language() or { '' }) == 'ru'
	assert l.button_positions()[0].y == 44
	mut r := new_resolution_select_modal(['select'], [Vec2{1, 1},
		Vec2{2, 2}, Vec2{3, 3}, Vec2{4, 4}, Vec2{5, 5}, Vec2{6, 6}], Vec2{6, 6})
	assert r.slider.value == 1
	assert (r.selected_resolution() or { Vec2{} }) == Vec2{6, 6}
	p := r.modal.window.content_origin() + Vec2{5, 21}
	r.tick(PointerInput{ position: p, clicked: true }, true)
	assert r.selected == 1
}

fn test_taskbar_and_hint() {
	mut m := WindowManager{
		screen: Vec2{640, 480}
	}
	id := m.add_window(.contacts, '', TWMWindow{ content_size: Vec2{100, 100}, title: 'contacts' }) or {
		panic(err)
	}
	mut t := TWMTaskbar{}
	t.resize(m.screen, 40, false)
	t.add_window(id)
	assert t.buttons(m)[0].active
	assert t.tick(mut m, Vec2{3, 453}, true, false)
	assert m.windows[0].window.minimized
	t.remove_window(id)
	for _ in 0 .. 30 {
		t.tick(mut m, Vec2{}, false, false)
	}
	assert t.entries.len == 0
	mut h := new_hint_box(Vec2{320, 240}, ['hello'], 20)
	for _ in 0 .. 51 {
		h.tick(Vec2{100, 100}, Vec2{640, 480})
	}
	assert h.alpha == 255
	assert h.quadrant == Vec2{1, 1}
	h.fade_out = true
	for _ in 0 .. 50 {
		assert !h.tick(Vec2{100, 100}, Vec2{640, 480})
	}
	assert h.tick(Vec2{100, 100}, Vec2{640, 480})
	assert h.alpha == 0
}

fn test_icon_grid_virtual_drop() {
	mut fs := TWMFilesystem{}
	fs.create_default_files()
	fs.add_dir('/folder/')
	fs.write_file('/', new_twm_file('doc', 'a', .document, [])) or { panic(err) }
	mut g := new_icon_grid('/', Vec2{260, 152}, false, mut fs) or { panic(err) }
	assert g.entries.len == 2
	assert g.entries[1].cell == Vec2{0, 1}
	p := g.cell_position(g.entries[1].cell) + Vec2{10, 10}
	action := g.tick(Vec2{}, PointerInput{ position: p, clicked: true, held: true }, false,
		.complete, true)
	assert action.kind == .selected
	drag :=
		g.tick(Vec2{}, PointerInput{ position: p + Vec2{4, 0}, held: true }, false, .complete, true)
	assert drag.kind == .begin_drag
	dest := g.cell_position(g.entries[0].cell) + Vec2{10, 10}
	result := g.drop(mut fs, drag.node, dest, .complete)
	assert result.moved
	assert result.destination == '/folder/'
	assert fs.item_count('/folder/') == 1
	g.finish_drag()
	g.refresh(g.bounds, mut fs) or { panic(err) }
	assert g.entries.len == 1
	assert g.selected_icon() == none
	mut browser := new_icon_grid('/folder/', Vec2{176, 80}, true, mut fs) or { panic(err) }
	assert browser.entries.len == 1
	bpos := browser.cell_position(Vec2{}) + Vec2{10, 10}
	assert browser.tick(Vec2{}, PointerInput{ position: bpos, clicked: true, held: true }, false,
		.complete, true).kind == .selected
	browser.tick(Vec2{}, PointerInput{ position: bpos }, false, .complete, true)
	assert browser.tick(Vec2{}, PointerInput{ position: bpos, clicked: true, held: true }, false,
		.complete, true).kind == .launch
}

fn test_taskbar_tutorial_unminimize() {
	mut m := WindowManager{
		screen: Vec2{640, 480}
	}
	id := m.add_window(.contacts, '', TWMWindow{ content_size: Vec2{100, 100} }) or { panic(err) }
	m.tutorial = .minimize_window
	assert m.toggle_minimize(id)
	m.tutorial = .unminimize_window
	m.taskbar_select(id)
	assert !m.windows[0].window.minimized
}
