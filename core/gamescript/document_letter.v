// Source: src/TWM/DocumentLetter.cs. Font metrics and random alphabet supplied by host.
module gamescript

pub struct DocumentLetter {
pub mut:
	original string
	display  string
	width    int
	glitched bool
	timer    int
}

pub fn new_document_letter(letter string, width int, glitched bool, alphabet []rune, mut rng RandomSource) DocumentLetter {
	mut d := DocumentLetter{
		original: letter
		display:  letter
		width:    width
		glitched: glitched && letter != ' '
	}
	if d.glitched { d.scramble(alphabet, mut rng) }
	return d
}

fn (mut d DocumentLetter) scramble(alphabet []rune, mut rng RandomSource) {
	roll := rng.next_int(100) + 1
	d.timer = rng.next_int(46) + 15
	d.display = if roll <= 75 && alphabet.len > 0 {
		alphabet[rng.next_int(alphabet.len)].str()
	} else {
		d.original
	}
}

pub fn (mut d DocumentLetter) tick(alphabet []rune, mut rng RandomSource) {
	if d.glitched {
		d.timer--
		if d.timer <= 0 { d.scramble(alphabet, mut rng) }
	}
}
