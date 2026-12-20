#+test
package neko

import "core:testing"
import "core:strings"

Capture :: struct {bytes: [4096]byte, used: int, refuse: bool}

collect :: proc(user: rawptr, text: string) -> bool {
	c := (^Capture)(user)
	if c.refuse || len(text) > len(c.bytes)-c.used {return false}
	c.used += copy(c.bytes[c.used:],transmute([]byte)text)
	return true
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
	c.refuse = true
	testing.expect(t,!present(&s,dst) && s.dirty)
	c.refuse = false
	line(&s,begin(&s),"東京 e\u0301")
	testing.expect(t,present(&s,dst))
	testing.expect(t,strings.contains(string(c.bytes[:c.used]),"\x1b[2J"))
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

@(test)
list_bounds :: proc(t: ^testing.T) {
	for count in 0..<16 {
		for rows in 0..<18 {
			for i in -1..<18 {
				state := List{i,12}
				a,b := visible(&state,count,rows)
				testing.expect(t,a >= 0 && b <= count && b-a == min(count,rows))
				if b > a {testing.expect(t,a <= state.selected && state.selected < b)}
			}
		}
	}
}
