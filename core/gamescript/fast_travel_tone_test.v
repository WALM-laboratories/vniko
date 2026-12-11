module gamescript

fn test_fast_travel_fades_world_tone_across_transfer() {
	mut menu := FastTravelMenu{
		state:       .closing
		opacity:     20
		current_map: 12
		selected:    FastTravelLocation{
			map_id:    14
			tile_pos:  Vec2{4, 5}
			direction: .right
		}
	}
	mut visual := MapVisualState{
		bulb_timer: 120
	}
	mut transfers := 0
	start := menu.tick(FastTravelMenuInput{})
	assert start.fade_to_black
	start.apply_screen_tone(mut visual)
	visual.tick(true)
	for _ in 0 .. 29 {
		action := menu.tick(FastTravelMenuInput{})
		assert action.transfer == none
		action.apply_screen_tone(mut visual)
		visual.tick(true)
	}
	assert visual.screen_tone.equals(tone_black)
	assert visual.draw_tone(tone_zero).equals(tone_black)
	arrival := menu.tick(FastTravelMenuInput{})
	assert arrival.fade_from_black
	if destination := arrival.transfer {
		assert destination.map_id == 14
		transfers++
	} else {
		assert false
	}
	// load_map retains the visual state on the destination map.
	arrival.apply_screen_tone(mut visual)
	visual.tick(true)
	assert visual.screen_tone.r > -255
	assert visual.screen_tone.r < 0
	for _ in 0 .. 29 {
		action := menu.tick(FastTravelMenuInput{})
		assert action.transfer == none
		action.apply_screen_tone(mut visual)
		visual.tick(true)
	}
	assert visual.screen_tone.equals(tone_zero)
	menu.tick(FastTravelMenuInput{})
	assert menu.state == .closed
	assert transfers == 1
}

fn test_fast_travel_cancel_or_same_map_does_not_change_tone() {
	for same_map in [false, true] {
		mut menu := FastTravelMenu{
			state:       .closing
			opacity:     20
			current_map: 12
			selected:    none
		}
		if same_map { menu.selected = FastTravelLocation{
				map_id: 12
			} }
		mut visual := MapVisualState{
			screen_tone: GameTone{-20, -10, 5}
		}
		action := menu.tick(FastTravelMenuInput{})
		assert !action.fade_to_black
		assert !action.fade_from_black
		assert action.transfer == none
		action.apply_screen_tone(mut visual)
		visual.tick(false)
		assert visual.screen_tone.equals(GameTone{-20, -10, 5})
		assert menu.state == .closed
	}
}
