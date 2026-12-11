// Source: src/EntitySaveData.cs
module gamescript

@[json_as_number]
pub enum Direction {
	none  = 0
	down  = 2
	left  = 4
	right = 6
	up    = 8
}
pub struct EntitySaveData {
pub mut:
	direction            Direction
	frame_index          int @[json: 'frameIndex']
	frame_timer          int @[json: 'frameTimer']
	collision_direction  int @[json: 'collisionDirection']
	current_page_index   int @[json: 'currentPageIndex']
	pos                  Vec2
	vel                  Vec2
	active               bool
	stop_timer           int @[json: 'stopTimer']
	move_route_index     int @[json: 'moveRouteIndex']
	wait_timer           int @[json: 'waitTimer']
	move_stuck_timer     int @[json: 'moveStuckTimer']
	jumping              bool
	moving               bool
	move_target          Vec2 @[json: 'moveTarget']
	id                   int
	ignore_map_collision bool       @[json: 'ignoreMapCollision']
	ignore_npc_collision bool       @[json: 'ignoreNpcCollision']
	move_route           ?MoveRoute @[json: 'moveRoute']
	stored_move_route    ?MoveRoute @[json: 'storedMoveRoute']
	move_route_forcing   bool       @[json: 'moveRouteForcing']
}
