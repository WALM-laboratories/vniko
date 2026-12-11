module gamescript

fn test_port_credit_card_preserves_original_thanks() {
	mut b := new_special_box(.credits)
	b.credits = parse_credit_lines('Спасибо за игру!')
	b.add_port_credits(['@credits Thanks for Playing!'], 'ru')
	assert b.credits.len == 7
	assert b.credits[1].center == port_credit_author
	assert b.credits[2].center == 'PS2 / PS3 / Xbox 360 / Linux'
	assert b.credits[4].center == 'Ответственность за жизнь Нико :3'
	assert b.credits.last().center == 'Спасибо за игру!'
	lines := b.credit_draw_lines()
	assert lines.first().y >= 0
	assert lines.last().y + 48 <= 480
}

fn test_other_cards_and_boxes_unchanged() {
	mut b := new_special_box(.credits)
	b.credits = parse_credit_lines('Original developers')
	b.add_port_credits(['@credits Original developers'], 'en')
	assert b.credits.len == 1
	assert b.credits[0].center == 'Original developers'
	mut text := new_special_box(.ending)
	text.add_port_credits(['@credits Thanks for Playing!'], 'en')
	assert text.credits.len == 0
	assert port_credit_lines('en')[4].center == 'Responsibility for Niko\'s life :3'
}

fn test_port_walk_credits_use_only_free_rows() {
	for i, line in port_credit_lines('ru') {
		pos := port_walk_credit_position(243, i, line.header, Vec2{0, 147 * 16}) or { panic('missing credit') }
		assert pos.x == 304
		assert pos.y == i * 32 + if line.header { 22 } else { 12 }
	}
	assert port_walk_credit_position(242, 0, true, Vec2{}) == none
	assert port_walk_credit_position(243, 0, true, Vec2{}) == none
	assert port_walk_credit_position(243, 5, true, Vec2{0, 147 * 16}) == none
}
