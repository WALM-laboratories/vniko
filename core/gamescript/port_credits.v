module gamescript

// Unofficial port attribution, separate from the original developer credits.
// Change this one constant to use a different public credit name.
pub const port_credit_author = 'WebMast'

pub fn port_credit_lines(lang string) []CreditLine {
	russian := lang == 'ru'
	return [
		CreditLine{center: if russian { 'Портирование на V' } else { 'Porting to V' }, header: true},
		CreditLine{center: port_credit_author},
		CreditLine{center: 'PS2 / PS3 / Xbox 360 / Linux', header: true},
		CreditLine{center: if russian { 'Идея режима' } else { 'Game mode concept' }, header: true},
		CreditLine{center: if russian { 'Ответственность за жизнь Нико :3' } else { 'Responsibility for Niko\'s life :3' }, header: true},
	]
}

// Add a block only to the original final thank-you card, never to other
// credit cards. The source marker is checked before localization.
pub fn (mut b SpecialBox) add_port_credits(original_parts []string, lang string) {
	if b.kind != .credits || original_parts != ['@credits Thanks for Playing!'] {
		return
	}
	mut lines := port_credit_lines(lang)
	lines << CreditLine{header: true}
	lines << b.credits
	b.credits = lines
}

// map243 has five free rows between the last original attribution (row 146)
// and the original thank-you text (row 153). These are visual-only lines;
// they do not create events, change collision or enter the save format.
pub fn port_walk_credit_position(map_id int, index int, small bool, camera Vec2) ?Vec2 {
	if map_id != 243 || index < 0 || index >= 5 { return none }
	p := Vec2{9 * 16 + 8, (147 + index) * 16} - camera
	if p.y < -16 || p.y > 256 { return none }
	return p.scale(2) + Vec2{0, if small { 22 } else { 12 }}
}
