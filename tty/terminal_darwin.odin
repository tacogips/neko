package tty

import ui ".."
import "core:sys/posix"
import "core:terminal"
import "core:c"

Session :: struct {
	saved: posix.termios,
 private_io: bool,
 input_fd, output_fd: posix.FD,
 control_user: rawptr,
 control_write: proc(rawptr, []byte) -> bool,
 restore_attr: proc(rawptr, posix.FD, ^posix.termios) -> bool,
	active: bool,
	restore_screen: bool,
	restore_keyboard: bool,
	buffer: [8192]byte,
	used: int,
	writer_user: rawptr,
	writer: proc(rawptr, []byte) -> bool,
}

available :: proc() -> bool {
	return bool(posix.isatty(posix.STDIN_FILENO)) && bool(posix.isatty(posix.STDOUT_FILENO))
}

size :: terminal.get_terminal_size

@(private)
write_once :: proc(user: rawptr, data: []byte) -> (int, bool) {
 fd := (^posix.FD)(user)
 n := posix.write(fd^, raw_data(data), c.size_t(len(data)))
 return int(n), n < 0 && posix.errno() == .EINTR
}

@(private)
send_with :: proc(data: []byte, user: rawptr, write: proc(rawptr, []byte) -> (int, bool)) -> bool {
 i := 0
 for i < len(data) {
  n, interrupted := write(user, data[i:])
  if n < 0 && interrupted {continue}
  if n <= 0 || n > len(data)-i {return false}
  i += n
 }
 return true
}

@(private)
send :: proc(data: []byte, fd: posix.FD = posix.STDOUT_FILENO) -> bool {
 local_fd := fd
 return send_with(data, &local_fd, write_once)
}

@(private)
input_fd :: proc(t: ^Session) -> posix.FD {return t.input_fd if t.private_io else posix.STDIN_FILENO}
@(private)
output_fd :: proc(t: ^Session) -> posix.FD {return t.output_fd if t.private_io else posix.STDOUT_FILENO}
@(private)
control_send :: proc(t: ^Session, data: []byte) -> bool {
 if t.control_write != nil {return t.control_write(t.control_user, data)}
 return send(data, output_fd(t))
}
@(private)
restore :: proc(t: ^Session) -> bool {
 if t.restore_attr != nil {return t.restore_attr(t.control_user, input_fd(t), &t.saved)}
 return posix.tcsetattr(input_fd(t), .TCSAFLUSH, &t.saved) == .OK
}

// Restore the screen and keyboard even if one of the two operations fails.
close :: proc(t: ^Session) -> bool {
	t.active = false
	if t.restore_screen && control_send(t, transmute([]byte)string("\x1b[0m\x1b[?25h\x1b[?1049l")) {
		t.restore_screen = false
	}
	// Drop queued UI input before re-enabling canonical processing on Darwin.
	if t.restore_keyboard && restore(t) {
		t.restore_keyboard = false
	}
	return !t.restore_screen && !t.restore_keyboard
}

open :: proc(t: ^Session) -> bool {
	if t.active || t.restore_screen || t.restore_keyboard || (!bool(posix.isatty(input_fd(t))) || !bool(posix.isatty(output_fd(t)))) || posix.tcgetattr(input_fd(t),&t.saved) != .OK {return false}
	mode := t.saved
	mode.c_lflag -= {.ECHO,.ECHONL,.ICANON,.ISIG,.IEXTEN}
	mode.c_iflag -= {.IXON}
	mode.c_cc[.VMIN] = 0
	mode.c_cc[.VTIME] = 1
	if posix.tcsetattr(input_fd(t),.TCSANOW,&mode) != .OK {return false}
	t.restore_keyboard = true
	t.restore_screen = true
	if !control_send(t, transmute([]byte)string("\x1b[?1049h\x1b[?25l")) {
		close(t)
		return false
	}
	t.active = true
	return true
}

// A timeout lets the host check size without installing a process signal handler.
read :: proc(t: ^Session, dst: []byte) -> (n: int, ok: bool) {
	if !t.active || len(dst) == 0 {return 0,false}
	count := posix.read(input_fd(t),raw_data(dst),c.size_t(len(dst)))
	return int(count),count >= 0
}

@(private)
send_frame :: proc(t: ^Session, data: []byte) -> bool {
	if t.writer != nil {return t.writer(t.writer_user, data)}
	return send(data, output_fd(t))
}

@(private)
buffered :: proc(user: rawptr, text: string) -> bool {
	t := (^Session)(user)
	if len(text) > len(t.buffer)-t.used {
		if !send_frame(t, t.buffer[:t.used]) {return false}
		t.used = 0
	}
	if len(text) > len(t.buffer) {return send_frame(t, transmute([]byte)text)}
	t.used += copy(t.buffer[t.used:],transmute([]byte)text)
	return true
}

draw :: proc(t: ^Session, s: ^ui.Screen, ansi: bool) -> bool {
	if ansi && !t.active {return false}
	t.used = 0
	if !ui.present(s,{t,buffered},ansi) {return false}
	if !send_frame(t, t.buffer[:t.used]) {
		if ansi {s.current, s.previous = s.previous, s.current}
		s.dirty = true
		return false
	}
	return true
}
