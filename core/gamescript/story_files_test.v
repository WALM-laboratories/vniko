module gamescript

fn test_story_files_use_original_names_and_restrictions() {
	mut w := GameWorld{}
	w.filesystem.create_default_files()
	w.filesystem.create_documents_folder()
	w.variables.set_variable(20, 4321)
	handle_game_script(mut w, 'safe_puzzle_write', 0) or { panic(err) }
	mut doc := w.filesystem.find_named_file(new_twm_file('doc', 'app_safe_document', .document, [])) or {
		panic('missing safe document')
	}
	assert doc.argument == ['document', '4321']
	handle_game_script(mut w, 'safe_puzzle_postgame_write', 0) or { panic(err) }
	doc = w.filesystem.find_named_file(doc) or { panic('missing postgame doc') }
	assert doc.argument == ['document_postgame', '4321']
	for scenario in 1 .. 3 {
		handle_game_script(mut w, 'Script.password${scenario}', 0) or { panic(err) }
		for i in 1 .. 5 {
			photo := w.filesystem.find_named_file(new_twm_file('photo',
				'oneshot_password_image_${i}_filename', .photo, [])) or { panic('missing photo') }
			assert photo.argument == ['scenario${scenario}/pw${i}']
			assert !photo.delete_restricted && !photo.move_restricted
		}
	}
	handle_game_script(mut w, 'Script.copy_journal', 0) or { panic(err) }
	journal := w.filesystem.find_named_file(new_twm_file('clover', 'app_journal', .journal, [])) or {
		panic('missing journal')
	}
	assert journal.delete_restricted && journal.move_restricted
	assert journal.parent_path == folder_mygamesoneshot
	handle_game_script(mut w, 'Script.create_boxes', 0) or { panic(err) }
	for i in 1 .. 4 {
		handle_game_script(mut w, 'Script.put_key_in_box(${i})', 0) or { panic(err) }
		assert w.filesystem.item_count('${folder_portals}portal_${i}_foldername/') == 3
	}
	key := w.filesystem.find_named_file(new_twm_file('doc', 'key_b_filename', .document, [])) or {
		panic('missing key')
	}
	assert key.argument == ['keyB']
	assert key.delete_restricted && !key.move_restricted
	w.filesystem.move_file(key, folder_portals + 'big_portal_foldername/')
	handle_game_script(mut w, 'Script.clear_boxes', 0) or { panic(err) }
	for i in 1 .. 4 {
		assert w.filesystem.item_count('${folder_portals}portal_${i}_foldername/') == 0
	}
	assert w.filesystem.item_count(folder_portals + 'big_portal_foldername/') == 0
}

fn test_story_gifts_and_save_erasure() {
	mut w := GameWorld{}
	w.filesystem.create_default_files()
	w.filesystem.create_documents_folder()
	w.flag_context.profiles = ['author']
	handle_game_script(mut w, 'create_author_prof_file', 0) or { panic(err) }
	assert !w.filesystem.file_type_exists(.author_profile)
	assert w.filesystem.file_type_exists(.niko_profile)
	assert w.filesystem.file_type_exists(.fromniko_wallpaper)
	handle_game_script(mut w, 'Script.copy_journal', 0) or { panic(err) }
	ensure_virtual_save_file(mut w.filesystem) or { panic(err) }
	w.set_flag(151, true)
	w.variables.set_variable(76, 7)
	result := handle_game_script(mut w, 'erase_game\nload_perma_flags', 0) or { panic(err) }
	assert result.yield_frame
	assert w.effects.last().kind == 'erase_game_save'
	assert !w.filesystem.file_type_exists(.journal)
	assert w.filesystem.file_exists(folder_mygamesoneshot + virtual_save_file)
	assert w.flags.is_flag_set(151, w.flag_context)
	handle_game_script(mut w, 'kill_perma_flags', 0) or { panic(err) }
	assert !w.flags.is_flag_set(151, w.flag_context)
	assert w.variables.get_variable(76) == 0
}

fn test_tower5_correct_tile_matches_cardinal_search() {
	mut w := GameWorld{}
	for y in 2 .. 14 {
		for x in 5 .. 16 {
			w.player.entity.set_tile(Vec2{x, y})
			w.variables.set_variable(7, -1)
			w.variables.set_variable(8, -1)
			handle_game_script(mut w, 'pixel_puzzle_niko_correct("s5")', 0) or { panic(err) }
			xx := w.variables.get_variable(7)
			yy := w.variables.get_variable(8)
			if xx != -1 {
				assert xx == x || yy == y
				assert tower_puzzle_solution_5[(yy - 2) * 11 + xx - 5] == 1
			}
		}
	}
}

fn test_original_qa_noop_does_not_touch_world() {
	mut w := GameWorld{}
	for script in ['loadQASave("Save12_redsky_done")', 'loadQASave("Save2_tutorial_done")',
		'loadQASave("Save9_ReachedGlen")', 'loadQASave("Save4_barrens_done")',
		'loadQASave("Save14_ReachedRefugeSky")', 'loadQASave("Save9_glen_done")',
		'loadQASave("Save16_ReachedRedGround")', 'loadQASave \\\n("Save2_RightBeforeEnteringMines")'] {
		handle_game_script(mut w, script, 0) or { panic(err) }
	}
	assert w.effects.len == 0
}
