// Source: src/Entities/MoveRoute.cs
module gamescript

pub struct MoveRoute {
pub mut:
	repeating bool @[json: 'repeat']
	skippable bool
	list      []MoveCommand
}
