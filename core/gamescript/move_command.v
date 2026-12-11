// Source: src/Entities/MoveCommand.cs
module gamescript

pub struct MoveCommand {
pub mut:
	code       int
	parameters []string
	audio_file ?AudioFile
}
