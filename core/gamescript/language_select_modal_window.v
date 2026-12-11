module gamescript

pub struct LanguageSelectModalWindow {
pub mut:
	modal   ModalWindow
	chooser ChooserControl
}

pub fn new_language_select_modal(lines []string, options []ChooserItem, current string) LanguageSelectModalWindow {
	mut modal := new_modal_window(.info, lines, false)
	modal.window.content_size = Vec2{160, lines.len * 12 + 52}
	mut chooser := new_chooser_control(Vec2{4, lines.len * 12 + 8}, 152, options, current)
	chooser.draw_languages_as_options = true
	return LanguageSelectModalWindow{
		modal:   modal
		chooser: chooser
	}
}

pub fn (m LanguageSelectModalWindow) selected_language() ?string {
	item := m.chooser.value() or { return none }
	return item.key
}

pub fn (m LanguageSelectModalWindow) button_positions() []Vec2 {
	return m.modal.button_positions().map(it + Vec2{0, 24})
}
