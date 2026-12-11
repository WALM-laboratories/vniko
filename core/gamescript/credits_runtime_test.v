module gamescript

fn test_credits_entity_initial_page_and_render_position() {
	mut w := GameWorld{tilemap: new_tile_map(243, Vec2{100, 100}) or { panic(err) }}
	event := Event{id: 18, name: '@text', x: 14, y: 33, pages: [EventPage{
		graphic: EventGraphic{direction: 2, opacity: 255}
		through: true
		list: [EventCommand{code: 101, parameters: ['Nightmargin']}, EventCommand{}]
	}, EventPage{
		condition: EventCondition{switch1_valid: true, switch1_id: 10}
		graphic: EventGraphic{direction: 2, opacity: 255}
		through: true
		list: [EventCommand{code: 101, parameters: [' ']}]
	}]}
	c := load_credits_text_entity(event, w) or { panic(err) }
	assert c.text == 'Nightmargin'
	assert c.entity.never_hash
	assert c.entity.always_on_bottom
	assert c.entity.draw_bottom(w.tilemap) == -2147483648
	assert !c.kill_after_update
	assert !c.small_font
	assert c.scale == 1
	assert c.draw_position(Vec2{0, 512}) or { panic('not drawn') } == Vec2{464, 44}
	assert c.draw_position(Vec2{}) == none
	assert !event.pages[0].always_on_bottom
	w.set_flag(10, true)
	blank := load_credits_text_entity(event, w) or { panic(err) }
	assert blank.kill_after_update
	assert blank.draw_position(Vec2{0, 512}) == none
}

fn test_credits_small_and_missing_text() {
	w := GameWorld{tilemap: new_tile_map(243, Vec2{100, 100}) or { panic(err) }}
	event := Event{id: 129, name: '@text_small', x: 14, y: 33, pages: [EventPage{
		graphic: EventGraphic{direction: 2}
		through: true
		list: [EventCommand{code: 101, parameters: ['Porting Support']}]
	}]}
	c := load_credits_text_entity(event, w) or { panic(err) }
	assert c.small_font
	assert c.draw_position(Vec2{0, 512}) or { panic('not drawn') } == Vec2{464, 54}
	bad := load_credits_text_entity(Event{name: '@text'}, w) or { panic(err) }
	assert bad.kill_after_update
}

fn test_credit_box_pixel_layout() {
	mut b := new_special_box(.credits)
	b.credits = parse_credit_lines('\\hTitle\\n\\lName\\rRole\\n')
	lines := b.credit_draw_lines()
	assert lines.len == 3
	assert lines.map(it.y) == [180, 216, 264]
	assert lines[1].left == 'Name'
	assert lines[1].right == 'Role'
	assert lines[0].scale == 2
	b.small_credits = true
	assert b.credit_draw_lines().map(it.y) == [210, 228, 252]
	assert b.credit_draw_lines()[0].scale == 1
}
