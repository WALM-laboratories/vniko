// Source: src/Entities/EventRunnerData.cs
module gamescript

@[json_as_number]
pub enum TextBoxStyle {
	gold_border
	no_border
}
@[json_as_number]
pub enum TextBoxArea {
	up
	middle
	down
}
pub struct EventRunnerData {
pub mut:
	commands                []EventCommand
	command_index           int          @[json: 'commandIndex']
	wait_timer              int          @[json: 'waitTimer']
	button_input_var_id     int          @[json: 'buttonInputVarId']
	selected_choice         int = -1          @[json: 'selectedChoice']
	current_choices_indent  int = -1          @[json: 'currentChoicesIndent']
	triggering_entity_id    int = -1          @[json: 'TriggeringEntityId']
	inner_runner            ?string      @[json: 'innerRunner'; raw]
	wait_for_map_transition bool         @[json: 'waitForMapTransition']
	current_text_box_style  TextBoxStyle @[json: 'currentTextBoxStyle']
	current_text_box_area   TextBoxArea = .down  @[json: 'currentTextBoxArea']
	event_id                int          @[json: 'eventId']
	event_page_number       int          @[json: 'eventPageNumber']
}
