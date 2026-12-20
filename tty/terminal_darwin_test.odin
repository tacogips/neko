#+test
package tty

import ui ".."
import "core:testing"
import "core:fmt"

@(test)
inactive_session_guards :: proc(t: ^testing.T) {
 session: Session
 s: ui.Screen
 testing.expect(t, ui.resize(&s, 2, 1))
 defer ui.destroy(&s)
 ui.line(&s, ui.begin(&s), "B")
 current := raw_data(s.current)
 previous := raw_data(s.previous)
 testing.expect(t, !draw(&session, &s, true))
 testing.expect(t, raw_data(s.current) == current && raw_data(s.previous) == previous)
 input: [1]byte
 n, ok := read(&session, input[:])
 testing.expect(t, !ok && n == 0)
 testing.expect(t, close(&session))
 testing.expect(t, close(&session))
}

Script_Writer :: struct {
 bytes: [65536]byte,
 used, calls, fail_at: int,
}

script_write :: proc(user: rawptr, data: []byte) -> bool {
 w := (^Script_Writer)(user)
 w.calls += 1
 if w.calls == w.fail_at {return false}
 if len(data) > len(w.bytes)-w.used {return false}
 w.used += copy(w.bytes[w.used:], data)
 return true
}

@(test)
flush_retry_preserves_frame :: proc(t: ^testing.T) {
 for ansi in ([2]bool{false, true}) {
  for large in ([2]bool{false, true}) {
   width, height := 2, 1
   if large {width, height = 4096, 3}
   s: ui.Screen
   testing.expect(t, ui.resize(&s, width, height))
   w: Script_Writer
   session := Session{active = true, writer_user = &w, writer = script_write}
   for &cell in s.current {cell.bytes[0] = 'A'; cell.n = 1}
   testing.expect(t, draw(&session, &s, true))
   ui.begin(&s)
   for &cell in s.current {cell.bytes[0] = 'B'; cell.n = 1}
   current, previous, storage := raw_data(s.current), raw_data(s.previous), raw_data(s.storage)
   allocator := s.allocator
   w.used, w.calls, w.fail_at = 0, 0, 1
   testing.expect(t, !draw(&session, &s, ansi))
   testing.expect(t, w.calls == 1 && w.used == 0 && s.dirty)
   testing.expect(t, (session.used == len(session.buffer)) if large else (session.used > 0 && session.used < len(session.buffer)))
   testing.expect(t, raw_data(s.current) == current && raw_data(s.previous) == previous && raw_data(s.storage) == storage)
   testing.expect(t, s.allocator == allocator)
   for cell in s.current {testing.expect(t, cell.n == 1 && cell.bytes[0] == 'B')}
   for cell in s.previous {testing.expect(t, cell.n == 1 && cell.bytes[0] == 'A')}
   w.used, w.calls, w.fail_at = 0, 0, 0
   testing.expect(t, draw(&session, &s, ansi))
   expected: [65536]byte
   n := 0
   if ansi {n += copy(expected[n:], transmute([]byte)string("\x1b[0m\x1b[2J"))}
   for y in 0..<height {
    if ansi {
     prefix := fmt.tprintf("\x1b[%d;1H\x1b[0m", y+1)
     n += copy(expected[n:], transmute([]byte)prefix)
    }
    for _ in 0..<width {expected[n] = 'B'; n += 1}
    if !ansi {expected[n] = '\n'; n += 1}
   }
   if ansi {n += copy(expected[n:], transmute([]byte)string("\x1b[0m"))}
   testing.expect(t, string(w.bytes[:w.used]) == string(expected[:n]))
   if ansi {
    testing.expect(t, !s.dirty && raw_data(s.current) == previous && raw_data(s.previous) == current)
    ui.begin(&s)
    for &cell in s.current {cell.bytes[0] = 'B'; cell.n = 1}
    w.used = 0
    testing.expect(t, draw(&session, &s, true) && w.used == 0)
   } else {
    testing.expect(t, s.dirty && raw_data(s.current) == current && raw_data(s.previous) == previous)
    s.dirty = false
    w.used = 0
    testing.expect(t, draw(&session, &s, false) && !s.dirty)
    testing.expect(t, string(w.bytes[:w.used]) == string(expected[:n]))
   }
   ui.destroy(&s)
  }
 }
}

import "core:sys/posix"
import "core:c"
foreign import system "system:System"
foreign system {
 openpty :: proc "c" (master, slave: ^c.int, name, term, win: rawptr) -> c.int ---
 usleep :: proc "c" (microseconds: c.uint) -> c.int ---
 _exit :: proc "c" (status: c.int) ---
}
PTY_Faults :: struct { fd, master: posix.FD, writes, fail_write: int, fail_restore: bool, captured: [128]byte, used: int }
pty_write :: proc(user: rawptr, data: []byte) -> bool {
 f := (^PTY_Faults)(user)
 f.writes += 1
 if f.writes == f.fail_write {return false}
 if !send(data, f.fd) {return false}
 // Drain before TCSAFLUSH: Darwin may wait for the slave's output queue.
 // Accumulate partial reads, with a one-second deadline for this small write.
 target := f.used + len(data)
 if target > len(f.captured) {return false}
 for _ in 0..<1000 {
  n := posix.read(f.master, raw_data(f.captured[f.used:target]), c.size_t(target-f.used))
  if n > 0 {f.used += int(n)}
  if f.used == target {return true}
  usleep(1000)
 }
 return false
}
pty_restore :: proc(user: rawptr, fd: posix.FD, saved: ^posix.termios) -> bool {
 if (^PTY_Faults)(user).fail_restore {return false}
 return posix.tcsetattr(fd, .TCSAFLUSH, saved) == .OK
}
@(test)
private_pty_lifecycle :: proc(t: ^testing.T) {
 pid := posix.fork()
 if !testing.expect(t, pid >= 0) {return}
 if pid == 0 {
  private_pty_probe(t)
  _exit(1 if testing.failed(t) else 0)
 }
 status: c.int
 for _ in 0..<5000 {
  result := posix.waitpid(pid, &status, {.NOHANG})
  if result == pid {
   testing.expect(t, posix.WIFEXITED(status) && posix.WEXITSTATUS(status) == 0)
   return
  }
  if result < 0 && posix.errno() != .EINTR {break}
  usleep(1000)
 }
 posix.kill(pid, .SIGKILL)
 for {
  result := posix.waitpid(pid, &status, {})
  if result == pid || (result < 0 && posix.errno() != .EINTR) {break}
 }
 testing.expect(t, false, "PTY lifecycle failed or exceeded deadline")
}

private_pty_probe :: proc(t: ^testing.T) {
 master, slave: c.int
 if !testing.expect(t, openpty(&master, &slave, nil, nil, nil) == 0) {return}
 defer posix.close(posix.FD(master))
 testing.expect(t, posix.fcntl(posix.FD(master), .SETFL, c.int(posix.O_NONBLOCK)) == 0)
 defer posix.close(posix.FD(slave))
 testing.expect(t, posix.fcntl(posix.FD(slave), .SETFL, c.int(posix.O_NONBLOCK)) == 0)
 f := PTY_Faults{fd = posix.FD(slave), master = posix.FD(master)}
 s := Session{private_io = true, input_fd = posix.FD(slave), output_fd = posix.FD(slave), control_user = &f, control_write = pty_write, restore_attr = pty_restore}
 original, mode, restored: posix.termios
 testing.expect(t, posix.tcgetattr(s.input_fd, &original) == .OK)
 testing.expect(t, open(&s) && s.active && !open(&s))
 testing.expect(t, posix.tcgetattr(s.input_fd, &mode) == .OK && .ICANON not_in mode.c_lflag && .ECHO not_in mode.c_lflag)
 buf: [128]byte
 testing.expect(t, string(f.captured[:f.used]) == "\x1b[?1049h\x1b[?25l")
 f.used = 0
 testing.expect(t, posix.write(posix.FD(master), raw_data(transmute([]byte)string("x")), 1) == 1)
 count, ok := read(&s, buf[:1])
 testing.expect(t, ok && count == 1 && buf[0] == 'x')
 count, ok = read(&s, buf[:0])
 testing.expect(t, !ok && count == 0)
 testing.expect(t, close(&s) && close(&s))
 testing.expect(t, string(f.captured[:f.used]) == "\x1b[0m\x1b[?25h\x1b[?1049l")
 f.used = 0
 testing.expect(t, posix.tcgetattr(s.input_fd, &restored) == .OK && restored == original)
 f.fail_write = f.writes+1
 f.fail_restore = true
 testing.expect(t, !open(&s) && !s.active && s.restore_keyboard && !open(&s))
 count, ok = read(&s, buf[:])
 testing.expect(t, !ok && count == 0)
 testing.expect(t, string(f.captured[:f.used]) == "\x1b[0m\x1b[?25h\x1b[?1049l")
 f.used = 0
 f.fail_restore = false
 testing.expect(t, close(&s) && !s.restore_keyboard && !s.restore_screen)
 testing.expect(t, posix.tcgetattr(s.input_fd, &restored) == .OK && restored == original)
 testing.expect(t, open(&s))
 testing.expect(t, string(f.captured[:f.used]) == "\x1b[?1049h\x1b[?25l")
 f.used = 0
 f.fail_write = f.writes+1
 testing.expect(t, !close(&s) && !s.active && s.restore_screen && !s.restore_keyboard)
 testing.expect(t, posix.tcgetattr(s.input_fd, &restored) == .OK && restored == original)
 testing.expect(t, !open(&s) && close(&s) && close(&s))
 testing.expect(t, string(f.captured[:f.used]) == "\x1b[0m\x1b[?25h\x1b[?1049l")
 f.used = 0
}

// Exercise the same byte-delivery loop used by the system writer with a
// deterministic sequence of syscall results.
Write_Steps :: struct {
 results: [8]int,
 count, calls, used: int,
 bytes: [1024]byte,
}
stepped_syscall :: proc(user: rawptr, data: []byte) -> (int, bool) {
 w := (^Write_Steps)(user)
 if w.calls >= w.count {return -1, false}
 n := w.results[w.calls]
 w.calls += 1
 if n == -2 {return -1, true} // interrupted system call
 if n <= 0 {return n, false}
 n = min(n, len(data))
 w.used += copy(w.bytes[w.used:], data[:n])
 return n, false
}
stepped_writer :: proc(user: rawptr, data: []byte) -> bool {
 return send_with(data, user, stepped_syscall)
}

@(test)
short_write_and_interrupted_frame_and_cleanup :: proc(t: ^testing.T) {
 w := Write_Steps{results = {1, -2, 1, 1024, 0, 0, 0, 0}, count = 4}
 session := Session{active = true, writer_user = &w, writer = stepped_writer}
 s: ui.Screen
 if !testing.expect(t, ui.resize(&s, 2, 1)) {return}
 defer ui.destroy(&s)
 ui.line(&s, ui.begin(&s), "AB")
 testing.expect(t, draw(&session, &s, false))
 testing.expect(t, w.calls == 4 && string(w.bytes[:w.used]) == "AB\n")
 w = Write_Steps{results = {2, -2, 3, 1024, 0, 0, 0, 0}, count = 4}
 session.control_user = &w
 session.control_write = stepped_writer
 session.restore_screen = true
 testing.expect(t, close(&session))
 testing.expect(t, w.calls == 4 && string(w.bytes[:w.used]) == "\x1b[0m\x1b[?25h\x1b[?1049l")
}

@(test)
zero_and_hard_error_stop_delivery :: proc(t: ^testing.T) {
 for failure in ([2]int{0, -1}) {
  w := Write_Steps{results = {2, failure, 1024, 0, 0, 0, 0, 0}, count = 3}
  session := Session{active = true, writer_user = &w, writer = stepped_writer}
  s: ui.Screen
  if !testing.expect(t, ui.resize(&s, 2, 1)) {return}
  ui.line(&s, ui.begin(&s), "AB")
  testing.expect(t, !draw(&session, &s, false))
  testing.expect(t, w.calls == 2 && string(w.bytes[:w.used]) == "AB" && s.dirty)
  ui.destroy(&s)
  w = Write_Steps{results = {2, failure, 1024, 0, 0, 0, 0, 0}, count = 3}
  session.control_user = &w
  session.control_write = stepped_writer
  session.restore_screen = true
  testing.expect(t, !close(&session) && session.restore_screen)
  testing.expect(t, w.calls == 2 && string(w.bytes[:w.used]) == "\x1b[")
 }
}

@(test)
real_write_failure_and_retry :: proc(t: ^testing.T) {
 for ansi in ([2]bool{false, true}) {
  fds: [2]posix.FD
  if !testing.expect(t, posix.pipe(&fds) == .OK) {return}
  defer posix.close(fds[0])
  s: ui.Screen
  if !testing.expect(t, ui.resize(&s, 2, 1)) {
   posix.close(fds[1])
   return
  }
  ui.line(&s, ui.begin(&s), "AB")
  current, previous, storage := raw_data(s.current), raw_data(s.previous), raw_data(s.storage)
  allocator := s.allocator
  session := Session{active = true, private_io = true, output_fd = fds[0]}
  testing.expect(t, !draw(&session, &s, ansi) && s.dirty)
  testing.expect(t, raw_data(s.current) == current && raw_data(s.previous) == previous && raw_data(s.storage) == storage && s.allocator == allocator)
  testing.expect(t, s.current[0].bytes[0] == 'A' && s.current[1].bytes[0] == 'B')
  session.output_fd = fds[1]
  testing.expect(t, draw(&session, &s, ansi))
  // EOF makes a missing retry write fail the assertion instead of blocking.
  posix.close(fds[1])
  bytes: [128]byte
  n := posix.read(fds[0], raw_data(bytes[:]), len(bytes))
  expected := "AB\n"
  if ansi {expected = "\x1b[0m\x1b[2J\x1b[1;1H\x1b[0mAB\x1b[0m"}
  testing.expect(t, n == len(expected) && string(bytes[:int(n)]) == expected)
  ui.destroy(&s)
 }
}
