package neko

import "core:fmt"

// The synchronous writer borrows each chunk until it returns. A false
// response aborts the frame and invalidates the diff baseline.
Sink :: struct {
	user: rawptr,
	write: proc(user: rawptr, text: string) -> bool,
}

@(private)
send :: proc(sink: Sink, text: string) -> bool {
	return sink.write(sink.user,text)
}

@(private)
styles := [Style]string{
	.Normal="\x1b[0m", .Title="\x1b[0;1m", .Accent="\x1b[0;36m",
	.Muted="\x1b[0;2m", .Warning="\x1b[0;33m", .Selected="\x1b[0;7m",
}

@(private)
emit :: proc(s: ^Screen, sink: Sink, ansi: bool) -> bool {
	if ansi && s.dirty && !send(sink,"\x1b[0m\x1b[2J") {return false}
	sent := false
	for y in 0..<s.height {
		start := y*s.width
		last := s.width
		if !ansi {
			for last > 0 && s.current[start+last-1] == {} {last -= 1}
		}
		pen := -1
		style := Style.Normal
		for x in 0..<last {
			i := start+x
			cell := &s.current[i]
			if cell.span == 1 || (ansi && !s.dirty && cell^ == s.previous[i]) {continue}
			if ansi {
				if pen != x {
					buf: [32]byte
					if !send(sink,fmt.bprintf(buf[:],"\x1b[%d;%dH",y+1,x+1)) {return false}
				}
				if pen < 0 || style != cell.style {
					if !send(sink,styles[cell.style]) {return false}
					style = cell.style
				}
				pen = x + (2 if cell.span == 2 else 1)
			}
			if !send(sink,string(cell.bytes[:cell.n]) if cell.n > 0 else " ") {return false}
			sent = true
		}
		if !ansi && !send(sink,"\n") {return false}
	}
	return !ansi || !sent || send(sink,"\x1b[0m")
}

// proofs/frame.qnt states the retry rule for one cell. Raven checks every state of that
// model, and tests/replay compares this procedure with its traces.
// Each successful terminal frame swaps buffers. Use begin before redrawing.
// Plain output is a complete snapshot and cannot acknowledge a terminal frame.
present :: proc(s: ^Screen, sink: Sink, ansi := true) -> bool {
	if sink.write == nil || s.storage == nil {return false}
	if !emit(s,sink,ansi) {
		s.dirty = true
		return false
	}
	if ansi {
		s.current,s.previous = s.previous,s.current
		s.dirty = false
	}
	return true
}
