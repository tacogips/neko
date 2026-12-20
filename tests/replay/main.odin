#+feature dynamic-literals
package main

import n "../.."
import q "../../vendor/raven/quint-odin"
import "core:os"
import "core:fmt"
import "core:strings"

State :: struct {
	screen: n.Screen,
	refuse, emitted, full: bool,
}

start :: proc(s: ^State,row: q.Row) -> bool {
	return n.resize(&s.screen,4,1)
}

write :: proc(user: rawptr, value: string) -> bool {
	s := (^State)(user)
	s.emitted = true
	if strings.contains(value,"\x1b[2J") {s.full = true}
	return !s.refuse
}

render :: proc(s: ^State,row: q.Row) -> bool {
	idx, ok := q.integer(row["glyph"])
	if !ok || idx < 0 || idx > 3 {return false}
	s.emitted,s.full = false,false
	s.refuse = row["op"].(string) == "refuse"
	glyphs := [4]string{"","日","X","本"}
	n.line(&s.screen,n.begin(&s.screen),glyphs[idx])
	done := n.present(&s.screen,{s,write})
	return done == !(s.refuse && s.emitted)
}

matches :: proc(s: ^State,row: q.Row) -> bool {
	dirty,a := row["dirty"].(bool)
	full,b := row["full"].(bool)
	emitted,c := row["emitted"].(bool)
	last,d := q.integer(row["last"])
	if !a || !b || !c || !d || last < 0 || last > 3 {return false}
	cell := s.screen.previous[0]
	glyphs := [4]string{"","日","X","本"}
	return dirty == s.screen.dirty && full == s.full && emitted == s.emitted &&
	       string(cell.bytes[:cell.n]) == glyphs[last]
}

main :: proc() {
	if len(os.args)<2 {os.exit(2)}
	m := q.Model(State){selector="op", matches=matches, actions={"init"=start,"paint"=render,"refuse"=render}}
	defer delete(m.actions)
	for file in os.args[1:] {
		s: State
		defer free_all(context.temp_allocator)
		ok := q.replay(m,&s,file)
		n.destroy(&s.screen)
		if !ok {os.exit(1)}
	}
	fmt.println("Replayed terminal frames",len(os.args)-1)
}
