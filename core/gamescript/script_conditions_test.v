module gamescript

fn test_script_position_conditions() {
	mut s := ScriptConditionalState{}
	r := s.evaluate('Script.px >= 4', ScriptConditionalInput{ player_tile: Vec2{4, 3} }) or {
		panic(err)
	}
	assert r.result == .yes
	r2 := s.evaluate('Script.py == 4', ScriptConditionalInput{ player_tile: Vec2{4, 3} }) or {
		panic(err)
	}
	assert r2.result == .no
}

fn test_script_clock() {
	mut s := ScriptConditionalState{}
	clock := ScriptClock{
		second:      56
		minute:      34
		hour:        12
		day_of_year: 123
	}
	assert s.countdown_update(clock)
	assert !s.countdown_update(clock)
	assert s.variables.get_variable(101) == 6
	assert s.variables.get_variable(109) == 1
}

fn test_script_unlock_and_password() {
	mut s := ScriptConditionalState{}
	s.evaluate('unlock_map :blue, ignored, :up', ScriptConditionalInput{
		map_id:                 12
		triggering_entity_tile: Vec2{2, 3}
	}) or { panic(err) }
	assert s.fast_travel.current_fast_travels()[0].direction == .up
	r := s.evaluate('$game_temp.countdown_password.downcase == "solstice"', ScriptConditionalInput{
		password_input: 'Solstice'
	}) or { panic(err) }
	assert r.result == .yes
}
