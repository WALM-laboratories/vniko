// Source: src/Entities/Event.cs
module gamescript

pub struct EventCondition {
pub mut:
	switch1_valid     bool
	switch2_valid     bool
	variable_valid    bool
	self_switch_valid bool
	switch1_id        int
	switch2_id        int
	variable_id       int
	variable_value    int
	self_switch_ch    string
}

pub struct EventGraphic {
pub mut:
	tile_id        int
	character_name string
	character_hue  int
	direction      int
	pattern        int
	opacity        int
	blend_type     int
}

pub struct EventPage {
pub mut:
	condition        EventCondition
	graphic          EventGraphic
	move_type        int
	move_speed       int = 2
	move_frequency   int = 2
	move_route       ?MoveRoute
	walk_anime       bool
	step_anime       bool
	direction_fix    bool
	through          bool
	always_on_top    bool
	always_on_bottom bool
	trigger          int
	list             []EventCommand
}

pub struct Event {
pub mut:
	id    int
	name  string
	x     int
	y     int
	pages []EventPage
}
