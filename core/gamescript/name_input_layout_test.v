module gamescript

fn test_original_name_input_layout_all_languages() {
	for lang in ['en', 'ru', 'ja', 'es', 'fr', 'it', 'pt_br', 'de', 'zh_cn', 'zh_cht', 'ko'] {
		m := new_name_input_menu(lang)
		first := m.letter_position(Vec2{})
		last := m.letter_position(Vec2{m.width - 1, 4})
		assert first.x >= 0
		assert last.x + 28 <= 640
		assert first.x + last.x + 28 == 640
		assert first.y == 180
		assert last.y + 32 == 340
		assert m.option_position(0) == Vec2{first.x, 348}
		assert m.option_position(1) == Vec2{last.x + 28 - 80, 348}
	}
	ru := new_name_input_menu('ru')
	assert ru.letter_position(Vec2{}) == Vec2{68, 180}
	assert ru.letter_position(Vec2{17, 4}) == Vec2{544, 308}
	assert name_input_slot_position(0) == Vec2{96, 48}
	assert name_input_slot_position(15) == Vec2{516, 48}
}

fn test_solstice_password_entry_uses_latin_letters_on_russian_grid() {
	mut m := new_name_input_menu('ru')
	m.open('old player name', true)
	mut input := LogicalInput{}
	for _ in 0 .. 9 {
		m.tick(input)
	}
	assert m.value == ''
	for letter in ['S', 'O', 'L', 'S', 'T', 'I', 'C', 'E'] {
		i := m.letters.index(letter)
		assert i >= 0
		m.cursor = Vec2{i % m.width, i / m.width}
		input.tick(LogicalInputFrame{})
		m.tick(input)
		input.tick(LogicalInputFrame{ buttons: [.ok] })
		m.tick(input)
	}
	assert m.value == 'SOLSTICE'
	m.cursor = Vec2{1, 5}
	input.tick(LogicalInputFrame{})
	m.tick(input)
	input.tick(LogicalInputFrame{ buttons: [.ok] })
	action := m.tick(input)
	assert action.submitted && action.password
	assert action.value.to_lower() == 'solstice'
}
