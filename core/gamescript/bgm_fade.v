module gamescript

// FmodManager.cs keeps a fade multiplier distinct from CurrentSongVolume.
// It is retained at fadeEndVol even after the interpolation is finished.
pub struct BgmFade {
pub mut:
	value   f32 = 1
	from    f32 = 1
	to      f32 = 1
	elapsed int
	total   int
}

pub fn (mut f BgmFade) start(from f32, to f32, ticks int) {
	f.from = from
	f.to = to
	f.total = if ticks > 0 { ticks } else { 0 }
	f.elapsed = 0
	f.value = if f.total > 0 { from } else { to }
}

// Returns true exactly once at the end of a fade to zero, for transport stop.
pub fn (mut f BgmFade) tick() bool {
	if f.elapsed >= f.total {
		return false
	}
	f.elapsed++
	if f.elapsed == f.total {
		f.value = f.to
		return f.to <= 0
	}
	f.value = f.from + (f.to - f.from) * (f32(f.elapsed) / f.total)
	return false
}

pub fn (f BgmFade) gain(song_volume int, user_volume int) f32 {
	return f32(song_volume) / 100 * f.value * (f32(user_volume) / 100)
}
