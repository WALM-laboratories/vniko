module gamescript

fn test_journal_overlay_does_not_steal_game_keyboard() {
	mut m := WindowManager{screen: Vec2{960, 540}}
	game := m.add_window(.oneshot, '', new_oneshot_window().window) or { panic(err) }
	journal := m.add_window(.journal, '', JournalWindow{}.window) or { panic(err) }
	assert m.focused_id() == journal
	assert m.keyboard_focused_id() == game
	m.bring_to_front(game)
	assert m.focused_id() == game
	assert m.display_order().map(it.id) == [journal, game]
	assert m.windows.map(it.id) == [game, journal]
	m.bring_to_front(journal)
	assert m.keyboard_focused_id() == game
	assert m.toggle_minimize(journal)
	assert m.display_order().filter(!it.window.minimized).map(it.id) == [game]
	assert m.toggle_minimize(journal)
	assert m.display_order().map(it.id) == [journal, game]
	assert m.toggle_minimize(game)
	assert m.keyboard_focused_id() == -1
}

fn test_journal_overlay_preserves_other_windows_and_modal_priority() {
	mut m := WindowManager{screen: Vec2{960, 540}}
	journal := m.add_window(.journal, '', JournalWindow{}.window) or { panic(err) }
	game := m.add_window(.oneshot, '', new_oneshot_window().window) or { panic(err) }
	assert m.display_order().map(it.id) == [journal, game]
	browser := m.add_window(.document, '/docs/', TWMWindow{content_size: Vec2{200, 100}}) or { panic(err) }
	assert m.keyboard_focused_id() == browser
	assert m.display_order().map(it.id) == [browser, journal, game]
	m.bring_to_front(game)
	assert m.keyboard_focused_id() == game
	assert m.display_order().map(it.id) == [journal, game, browser]
	m.windows[m.index(game)].window.modal_open = true
	assert m.display_order().map(it.id) == [game, browser, journal]
	m.windows[m.index(game)].window.modal_open = false
	m.windows[m.index(game)].window.maximized = true
	assert m.display_order()[0].id == game
	m.windows[m.index(game)].window.maximized = false
	m.request_close(journal)
	m.flush_removals()
	assert m.display_order().map(it.id) == [game, browser]
}
