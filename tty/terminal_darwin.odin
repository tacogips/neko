package tty

import ui ".."
import "core:sys/posix"
import "core:terminal"
import "core:c"

Session :: struct {
	saved: posix.termios,
	active: bool,
	buffer: [8192]byte,
	used: int,
}

available :: proc() -> bool {
	return bool(posix.isatty(posix.STDIN_FILENO)) && bool(posix.isatty(posix.STDOUT_FILENO))
}

size :: terminal.get_terminal_size

@(private)
send :: proc(data: []byte) -> bool {
	i := 0
	for i < len(data) {
		n := posix.write(posix.STDOUT_FILENO, raw_data(data[i:]), c.size_t(int(len(data))-i))
		if n <= 0 {return false}
		i += int(n)
	}
	return true
}

// Restore the screen and keyboard even if one of the two operations fails.
close :: proc(t: ^Session) -> bool {
	if !t.active {return true}
	output := send(transmute([]byte)string("\x1b[0m\x1b[?25h\x1b[?1049l"))
	// Drop queued UI input before re-enabling canonical processing on Darwin.
	if posix.tcsetattr(posix.STDIN_FILENO,.TCSAFLUSH,&t.saved) != .OK {return false}
	t.active = false
	return output
}

open :: proc(t: ^Session) -> bool {
	if t.active || !available() || posix.tcgetattr(posix.STDIN_FILENO,&t.saved) != .OK {return false}
	mode := t.saved
	mode.c_lflag -= {.ECHO,.ECHONL,.ICANON,.ISIG,.IEXTEN}
	mode.c_iflag -= {.IXON}
	mode.c_cc[.VMIN] = 0
	mode.c_cc[.VTIME] = 1
	if posix.tcsetattr(posix.STDIN_FILENO,.TCSANOW,&mode) != .OK {return false}
	t.active = true
	if !send(transmute([]byte)string("\x1b[?1049h\x1b[?25l")) {
		close(t)
		return false
	}
	return true
}

// A timeout lets the host check size without installing a process signal handler.
read :: proc(t: ^Session, dst: []byte) -> (n: int, ok: bool) {
	if !t.active || len(dst) == 0 {return 0,false}
	count := posix.read(posix.STDIN_FILENO,raw_data(dst),c.size_t(len(dst)))
	return int(count),count >= 0
}

@(private)
buffered :: proc(user: rawptr, text: string) -> bool {
	t := (^Session)(user)
	if len(text) > len(t.buffer)-t.used {
		if !send(t.buffer[:t.used]) {return false}
		t.used = 0
	}
	if len(text) > len(t.buffer) {return send(transmute([]byte)text)}
	t.used += copy(t.buffer[t.used:],transmute([]byte)text)
	return true
}

draw :: proc(t: ^Session, s: ^ui.Screen, ansi: bool) -> bool {
	if ansi && !t.active {return false}
	t.used = 0
	if !ui.present(s,{t,buffered},ansi) {return false}
	if !send(t.buffer[:t.used]) {
		s.dirty = true
		return false
	}
	return true
}
