module gamescript

fn test_geometry() {
	a := Vec2{3, 4}
	assert (a + Vec2{1, 2}).equals(Vec2{4, 6})
	r := Rect{0, 0, 10, 20}
	assert r.is_vec2_in_rect(Vec2{10, 20})
	assert !r.is_vec2_in_rect(Vec2{11, 20})
	assert r.shrink(2).equals(Rect{2, 2, 6, 16})
	assert rect_overlap(r, Rect{10, 20, 1, 1})
}

fn test_variables() {
	mut m := new_variable_manager(false)
	assert m.set_variable(47, 6)
	assert m.get_variable(47) == 6
	assert !m.set_variable(125, 1)
	assert new_variable_manager(true).total_variables == 25
}

fn test_flags() {
	mut m := new_flag_manager(false)
	ctx := FlagContext{
		wallpapers: ['lamp']
	}
	assert m.is_flag_set(25, ctx)
	assert m.is_flag_set(401, ctx)
	assert m.set_flag(63)
	assert m.is_flag_set(63, ctx)
	assert m.unset_flag(63)
	assert !m.is_flag_set(63, ctx)
}

fn test_self_switches() {
	mut m := SelfSwitchManager{}
	m.set_self_switch('map1', 1, 'A')
	assert m.is_self_switch_set('map1', 1, 'A')
	assert !m.is_self_switch_set('map2', 1, 'A')
	m.unset_self_switch('map1', 1, 'A')
	assert m.get_self_switches_data().len == 0
}

fn test_po() {
	result := parse_po('msgid "hello=Hi"\nmsgstr "Hello"\n" world"', true) or { panic(err) }
	assert result['hello'] == 'Hello world'
}

fn test_flash() {
	mut m := FlashManager{}
	m.start_flash(color_white, 2)
	m.update()
	d := m.draw_state() or { panic('missing draw state') }
	assert d.color.a == 127
	m.update()
	if _ := m.draw_state() { assert false
	 }
}

fn test_ease() {
	assert approach_int(10, 0, 0.01) == 1
	assert ease_in(0, 100, 0, 10) == 0
	assert ease_out(0, 100, 10, 10) == 100
}
