module gamescript

struct EdLocaleRandom {}

fn (mut r EdLocaleRandom) next_int(n int) int { return 0 }
fn (mut r EdLocaleRandom) next_unit() f32 { return 0 }

fn ed_locale_fixture() !LanguageManager {
	mut l := LanguageManager{}
	l.load_catalog(LocaleFile{category: 'common', parse_keys: false}, 'msgid "So you actually made it here."\nmsgstr "Значит, тебе всё-таки удалось сюда добраться."\nmsgid "Continue?"\nmsgstr "Продолжить?"\n')!
	l.load_catalog(LocaleFile{category: 'map', parse_keys: false}, 'msgid "Continue?"\nmsgstr "Дальше?"\n')!
	return l
}

fn test_nested_common_event_60_ed_text_uses_common_catalog() {
	mut w := GameWorld{}
	// Actual commands 1 and 2 of common event 60, Ed hallway 1.
	w.common_events[60] = CommonEvent{id: 60, list: [
		EventCommand{code: 355, parameters: ['EdText.info("So you actually made it ']},
		EventCommand{code: 655, parameters: ['here.")']},
	]}
	mut r := new_event_runner([EventCommand{code: 117, parameters: ['60']}], 1, 2, -1)
	mut rng := EdLocaleRandom{}
	r.tick(mut w, EventInput{}, mut rng, 100)!
	r.tick(mut w, EventInput{}, mut rng, 100)!
	assert w.effects.len == 1
	e := w.effects[0]
	assert e.kind == 'ed_text'
	assert e.args[1] == '-1'
	l := ed_locale_fixture()!
	assert l.ed_text_message(e.args[1].int(), e.args[0], '')! == 'Значит, тебе всё-таки удалось сюда добраться.'
	assert l.ed_text_message(r.data.event_page_number, e.args[0], '')! == 'So you actually made it here.'
}

fn test_map_ed_text_keeps_map_catalog() {
	mut w := GameWorld{}
	mut r := new_event_runner([EventCommand{code: 355, parameters: ['EdText.info("Continue?")']}], 1, 2, -1)
	mut rng := EdLocaleRandom{}
	r.tick(mut w, EventInput{}, mut rng, 100)!
	e := w.effects[0]
	assert e.args[1] == '2'
	assert (ed_locale_fixture()!).ed_text_message(e.args[1].int(), e.args[0], '')! == 'Дальше?'
}

fn test_nested_conditional_ed_text_uses_common_catalog() {
	mut w := GameWorld{}
	w.common_events[61] = CommonEvent{id: 61, list: [
		EventCommand{code: 111, parameters: ['12', 'EdText.yesno("Continue?")']},
		EventCommand{code: 412},
	]}
	mut r := new_event_runner([EventCommand{code: 117, parameters: ['61']}], 1, 2, -1)
	mut rng := EdLocaleRandom{}
	r.tick(mut w, EventInput{}, mut rng, 100)!
	r.tick(mut w, EventInput{}, mut rng, 100)!
	e := w.effects[0]
	assert e.args[1] == '-1'
	assert (ed_locale_fixture()!).ed_text_message(e.args[1].int(), e.args[0], '')! == 'Продолжить?'
	w.effects.clear()
	r.tick(mut w, EventInput{ui_done: true, modal_yes: true}, mut rng, 100)!
	assert r.finished()
}
