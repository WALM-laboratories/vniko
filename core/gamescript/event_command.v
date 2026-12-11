// Source: src/Entities/EventCommand.cs
module gamescript

pub struct EventCommand {
pub mut:
	code       int
	indent     int
	parameters []string
	move_route ?MoveRoute
	audio_file ?AudioFile
}
