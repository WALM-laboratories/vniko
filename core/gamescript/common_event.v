// Source: src/Entities/CommonEvent.cs
module gamescript

pub struct CommonEvent {
pub mut:
	id        int
	name      string
	trigger   int
	switch_id int
	list      []EventCommand
}
