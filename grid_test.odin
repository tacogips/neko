#+test
package neko

import "core:testing"
import "core:strings"
import "core:mem"

Capture :: struct {bytes: [4096]byte, used: int, refuse: bool, limit: int, refused: int}

collect :: proc(user: rawptr, text: string) -> bool {
	c := (^Capture)(user)
	if c.refuse || (c.limit > 0 && c.used+len(text) > c.limit) || len(text) > len(c.bytes)-c.used {c.refused += 1; return false}
	c.used += copy(c.bytes[c.used:],transmute([]byte)text)
	return true
}

@(test)
list_extremes :: proc(t: ^testing.T) {
	counts := [20]int{min(int),-1,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,max(int)-1,max(int)}
	rows_values := [22]int{min(int),-1,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,max(int)-1,max(int)}
	selected_values := [22]int{min(int),-1,0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,max(int)-1,max(int)}
	origins := [8]int{min(int),-2,-1,0,1,12,max(int)-1,max(int)}
	for count in counts {for rows in rows_values {for selected in selected_values {for first in origins {
		state := List{selected,first}
		a,b := visible(&state,count,rows)
		if count <= 0 {
			testing.expect(t,a == 0 && b == 0 && state.selected == 0 && state.first == 0)
		} else {
			i := clamp(selected,0,count-1)
			testing.expect(t,state.selected == i)
			if rows <= 0 {
				testing.expect(t,a == 0 && b == 0 && state.first == first)
			} else {
				n := min(count,rows)
				origin := clamp(first,max(0,i+1-n),min(i,count-n))
				testing.expect(t,a == origin && b == origin+n && state.first == origin)
			}
		}
	}}}}
	state := List{0,-1}
	a,b := visible(&state,5,3)
	testing.expect(t,a == 0 && b == 3 && state.first == 0)
}

@(test)
list_rows_and_styles :: proc(t: ^testing.T) {
	area0 := Rect{2,3,4,5}
	cuts := [3]int{-1,2,9}
	for cut in cuts {
		a,b := split(area0,.Vertical,cut)
		h := clamp(cut,0,5)
		testing.expect(t,a == (Rect{2,3,4,h}) && b == (Rect{2,3+h,4,5-h}))
	}
}

@(test)
styled_frame_pair :: proc(t: ^testing.T) {
	s: Screen
	if !resize(&s,4,4) {testing.expect(t,false); return}
	defer destroy(&s)
	c: Capture
	for frame in 0..<2 {
		top, rest := split(begin(&s),.Vertical,1)
		area, bottom := split(rest,.Vertical,2)
		testing.expect(t,top == (Rect{0,0,4,1}) && bottom == (Rect{0,3,4,1}))
		state := List{1+frame,1}
		list_row(&s,area,state,0,"bad")
		list_row(&s,area,state,1,"AA")
		list_row(&s,area,state,2,"BB")
		list_row(&s,area,state,3,"bad")
		c.used = 0
		testing.expect(t,present(&s,{&c,collect},false))
		testing.expect_value(t,string(c.bytes[:c.used]), "\n> AA\n  BB\n\n" if frame == 0 else "\n  AA\n> BB\n\n")
		c.used = 0
		testing.expect(t,present(&s,{&c,collect}))
		if frame == 0 {
			testing.expect_value(t,string(c.bytes[:c.used]),"\x1b[0m\x1b[2J\x1b[1;1H\x1b[0m    \x1b[2;1H\x1b[0;36m> \x1b[0;7mAA\x1b[3;1H\x1b[0;36m  \x1b[0mBB\x1b[4;1H\x1b[0m    \x1b[0m")
		} else {
			testing.expect_value(t,string(c.bytes[:c.used]),"\x1b[2;1H\x1b[0;36m \x1b[2;3H\x1b[0mAA\x1b[3;1H\x1b[0;36m>\x1b[3;3H\x1b[0;7mBB\x1b[0m")
		}
	}
	// Restore frame one, then refuse the first label byte of the styled diff.
	_, rest := split(begin(&s),.Vertical,1)
	area, _ := split(rest,.Vertical,2)
	list_row(&s,area,List{1,1},1,"AA")
	list_row(&s,area,List{1,1},2,"BB")
	c.used = 0
	testing.expect(t,present(&s,{&c,collect}))
	old: [16]Cell
	copy(old[:],s.previous)
	previous := raw_data(s.previous)
	_, rest = split(begin(&s),.Vertical,1)
	area, _ = split(rest,.Vertical,2)
	list_row(&s,area,List{2,1},1,"AA")
	list_row(&s,area,List{2,1},2,"BB")
	prefix := "\x1b[2;1H\x1b[0;36m \x1b[2;3H\x1b[0m"
	c.used = 0
	c.limit = len(prefix)
	testing.expect(t,!present(&s,{&c,collect}) && c.refused == 1 && s.dirty)
	testing.expect_value(t,string(c.bytes[:c.used]),prefix)
	testing.expect(t,raw_data(s.previous) == previous)
	for cell, i in s.previous {testing.expect(t,cell == old[i])}
	c.used = 0
	c.limit = 0
	testing.expect(t,present(&s,{&c,collect}))
	testing.expect_value(t,string(c.bytes[:c.used]),"\x1b[0m\x1b[2J\x1b[1;1H\x1b[0m    \x1b[2;1H\x1b[0;36m  \x1b[0mAA\x1b[3;1H\x1b[0;36m> \x1b[0;7mBB\x1b[4;1H\x1b[0m    \x1b[0m")
	c.used = 0
	_, rest = split(begin(&s),.Vertical,1)
	area, _ = split(rest,.Vertical,2)
	list_row(&s,area,List{2,1},1,"AA")
	list_row(&s,area,List{2,1},2,"BB")
	testing.expect(t,present(&s,{&c,collect}) && c.used == 0)

}

@(test)
diff_and_recovery :: proc(t: ^testing.T) {
	s: Screen
	testing.expect(t,resize(&s,8,2))
	defer destroy(&s)
	c: Capture
	dst := Sink{&c,collect}
	for i in 0..<2 {
		area := begin(&s)
		testing.expect(t,line(&s,area,"東京 e\u0301") == 6)
		testing.expect(t,present(&s,dst))
		testing.expect(t,(c.used == 0) == (i == 1))
		c.used = 0
	}
	line(&s,begin(&s),"x")
	previous := raw_data(s.previous)
	old := make([]Cell,len(s.previous))
	defer delete(old)
	copy(old,s.previous)
	c.limit = 12
	testing.expect(t,!present(&s,dst) && s.dirty && c.used > 0)
	testing.expect(t,c.refused == 1 && raw_data(s.previous) == previous && s.previous[0] == old[0])
	testing.expect_value(t,string(c.bytes[:c.used]),"\x1b[1;1H\x1b[0mx ")
	for cell, i in s.previous {testing.expect(t,cell == old[i])}
	c.limit = 0
	c.used = 0
	// Retry the pending frame without clearing or redrawing it.
	testing.expect(t,present(&s,dst))
	testing.expect_value(t,string(c.bytes[:c.used]),"\x1b[0m\x1b[2J\x1b[1;1H\x1b[0mx       \x1b[2;1H\x1b[0m        \x1b[0m")
	c.used = 0
	line(&s,begin(&s),"x")
	testing.expect(t,present(&s,dst) && c.used == 0)
	c.used = 0
	line(&s,begin(&s),"東京 e\u0301")
	testing.expect(t,present(&s,dst))
	testing.expect(t,strings.contains(string(c.bytes[:c.used]),"東京"))
	c.used = 0
	line(&s,begin(&s),"東京 e\u0301")
	testing.expect(t,present(&s,dst) && c.used == 0)
	c.used = 0
	line(&s,begin(&s),"x")
	testing.expect(t,present(&s,dst))
	testing.expect(t,strings.contains(string(c.bytes[:c.used]),"x  "))
	testing.expect(t,!resize(&s,4096,4096) && s.width == 8)
}

@(test)
clipping_and_controls :: proc(t: ^testing.T) {
	s: Screen
	testing.expect(t,resize(&s,5,1))
	defer destroy(&s)
	left,right := split(begin(&s),.Horizontal,3)
	testing.expect(t,line(&s,left,"日本") == 2)
	testing.expect(t,line(&s,right,"B") == 1)
	line(&s,{1,0,1,1},"A")
	c: Capture
	testing.expect(t,present(&s,{&c,collect},false))
	testing.expect_value(t,string(c.bytes[:c.used])," A B\n")
	c.used = 0
	line(&s,begin(&s),"\x1b[2J\n")
	testing.expect(t,present(&s,{&c,collect},false))
	testing.expect_value(t,string(c.bytes[:c.used]),"?[2J?\n")
}

// Each instance owns at most one live screen allocation in this test.
Resize_Allocator :: struct {
	backing: mem.Allocator,
	live: rawptr,
	allocations, frees, wrong_frees, denials: int,
	deny: bool,
}

resize_allocator_proc :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	a := (^Resize_Allocator)(data)
	if (mode == .Alloc || mode == .Alloc_Non_Zeroed) && a.deny {
		a.deny = false
		a.denials += 1
		return nil, .Out_Of_Memory
	}
	if mode == .Free && old_memory != nil {
		if old_memory != a.live {a.wrong_frees += 1} else {a.frees += 1; a.live = nil}
	}
	result, err := a.backing.procedure(a.backing.data,mode,size,alignment,old_memory,old_size,loc)
	if (mode == .Alloc || mode == .Alloc_Non_Zeroed) && err == nil && result != nil {
		a.allocations += 1
		a.live = raw_data(result)
	}
	return result, err
}

@(test)
resize_transaction_ownership :: proc(t: ^testing.T) {
	a := Resize_Allocator{backing=context.allocator}
	b := Resize_Allocator{backing=context.allocator}
	aa := mem.Allocator{procedure=resize_allocator_proc,data=&a}
	bb := mem.Allocator{procedure=resize_allocator_proc,data=&b}
	s: Screen
	if !resize(&s,4,4,aa) {testing.expect(t,false); return}
	defer destroy(&s)
	c: Capture
	line(&s,begin(&s),"old")
	testing.expect(t,present(&s,{&c,collect}))
	line(&s,begin(&s),"new")
	c.used = 0
	testing.expect(t,present(&s,{&c,collect},false))
	snapshot: [4096]byte
	snapshot_len := copy(snapshot[:],c.bytes[:c.used])
	storage := raw_data(s.storage)
	current := raw_data(s.current)
	previous := raw_data(s.previous)
	dirty := s.dirty
	old_current, old_previous: [16]Cell
	copy(old_current[:],s.current)
	copy(old_previous[:],s.previous)
	b.deny = true
	testing.expect(t,!resize(&s,5,4,bb))
	testing.expect(t,b.denials == 1 && b.allocations == 0 && b.frees == 0)
	testing.expect(t,s.width == 4 && s.height == 4 && s.dirty == dirty)
	testing.expect(t,raw_data(s.storage) == storage && raw_data(s.current) == current && raw_data(s.previous) == previous)
	for cell, i in s.current {testing.expect(t,cell == old_current[i])}
	for cell, i in s.previous {testing.expect(t,cell == old_previous[i])}
	testing.expect(t,a.allocations == 1 && a.frees == 0 && a.live == storage)
	testing.expect(t,s.allocator.data == aa.data && s.allocator.procedure == aa.procedure)
	c.used = 0
	testing.expect(t,present(&s,{&c,collect},false))
	testing.expect_value(t,string(c.bytes[:c.used]),string(snapshot[:snapshot_len]))
	testing.expect_value(t,string(c.bytes[:c.used]),"new\n\n\n\n")
	line(&s,begin(&s),"old")
	c.used = 0
	testing.expect(t,present(&s,{&c,collect}) && c.used == 0)
	if !resize(&s,5,4,bb) {testing.expect(t,false); return}
	testing.expect(t,a.frees == 1 && a.live == nil && a.wrong_frees == 0)
	testing.expect(t,b.allocations == 1 && b.live == raw_data(s.storage) && b.frees == 0)
	testing.expect(t,begin(&s) == (Rect{0,0,5,4}))
	c.used = 0
	testing.expect(t,present(&s,{&c,collect}) && c.used > 0)
	destroy(&s)
	testing.expect(t,s.storage == nil && s.width == 0 && s.height == 0)
	testing.expect(t,b.frees == 1 && b.live == nil && b.wrong_frees == 0)
}
