module gamescript

// ScriptParser.cs watcher_tell_time, using local host hour.
pub fn watcher_period(hour int) int {
	return if hour >= 6 && hour < 12 {
		0
	} else if hour >= 12 && hour < 17 {
		1
	} else if hour >= 17 {
		2
	} else {
		3
	}
}
