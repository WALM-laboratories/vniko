module core

fn parse_csv_grid_reference(text string, w int, h int) ![][]int {
	mut flat := []int{}
	for line in text.replace('\r', '').split('\n') {
		for tok in line.split(',') {
			t := tok.trim_space()
			if t.len > 0 { flat << t.int() }
		}
	}
	if flat.len < w * h { return error('short CSV') }
	mut grid := [][]int{len: h, init: []int{len: w}}
	for y in 0 .. h {
		for x in 0 .. w { grid[y][x] = flat[y * w + x] }
	}
	return grid
}

fn test_csv_parser_matches_reference() {
	for csv in ['1,2,3,\r\n4,5,6,', ' , 1, 2,\t3,\n4,5,6,7,', '0,-1,+2,32767, 48, 400', '1\n2\n3\n4\n5\n6'] {
		assert parse_csv_grid(csv, 3, 2)! == parse_csv_grid_reference(csv, 3, 2)!
	}
	parse_csv_grid('1,2', 3, 2) or { return }
	assert false
}
