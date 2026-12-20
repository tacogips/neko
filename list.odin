package neko

List :: struct {
	selected, first: int,
}

// Returns the half-open interval of visible items. Selection survives an
// empty viewport. The caller owns the data and formats only visible rows.
visible :: proc(state: ^List, count, rows: int) -> (first, end: int) {
	if count <= 0 {
		state^ = {}
		return 0, 0
	}
	i := clamp(state.selected, 0, count-1)
	state.selected = i
	if rows <= 0 {return 0, 0}
	length := min(count, rows)
	state.first = clamp(state.first, max(0, i+1-length), min(i, count-length))
	return state.first, state.first + min(rows,count)
}

list_row :: proc(s: ^Screen, area: Rect, state: List, index: int, text: string) {
	if index < state.first || state.first < 0 || index-state.first >= area.h {return}
	row := Rect{area.x,area.y + (index-state.first),area.w,1}
	lead, body := split(row,.Horizontal,2)
	selected := index == state.selected
	line(s,lead,"> " if selected else "  ",.Accent)
	line(s,body,text,.Selected if selected else .Normal)
}
