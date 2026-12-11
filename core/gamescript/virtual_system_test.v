module gamescript

fn test_virtual_filesystem() {
	mut fs := TWMFilesystem{}
	fs.create_default_files()
	fs.create_documents_folder()
	fs.create_oneshot_file() or { panic(err) }
	assert fs.file_exists('/oneshot_appname')
	fs.create_move_tutorial_files() or { panic(err) }
	file := fs.find_named_file(new_twm_file('doc', tutorial_dummy_file_name,
		.dummy_file_for_tutorials, [])) or { panic('file absent') }
	fs.move_file(file, folder_movefile_folder2)
	assert !fs.file_exists(folder_movefile_folder1 + tutorial_dummy_file_name)
	assert fs.file_exists(folder_movefile_folder2 + tutorial_dummy_file_name)
	data := fs.get_save_data()
	mut restored := TWMFilesystem{}
	restored.load_save_data(data) or { panic(err) }
	assert restored.file_exists(folder_movefile_folder2 + tutorial_dummy_file_name)
	assert restored.file_exists('/oneshot_appname')
}

fn test_fog_state() {
	mut f := new_fog('fog', Vec2{64, 64}, 0, 0.5, .normal, 8, -8)
	f.update()
	state := f.draw_state(Vec2{0, 0}, tone_white) or { panic('missing fog state') }
	assert state.offset.x == -63
	assert state.offset.y == -1
}
