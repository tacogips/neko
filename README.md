# Neko

An immediate-mode terminal UI library in Odin. The design draws on
[Ratatui rendering](https://ratatui.rs/concepts/rendering/),
[Buffer](https://docs.rs/ratatui/latest/ratatui/buffer/struct.Buffer.html)
and [layout](https://ratatui.rs/concepts/layout/). This implementation uses Odin
standard packages at runtime. Raven is a verification-only submodule.

Add with `git submodule add https://github.com/tacogips/neko.git vendor/neko`.
From a package adjacent to vendor, a one-frame snapshot looks like this.

```odin
package main

import ui "vendor/neko"
import tty "vendor/neko/tty"

main :: proc() {
    s: ui.Screen
    defer ui.destroy(&s)
    if !ui.resize(&s, 40, 2) {return}
    title, body := ui.split(ui.begin(&s), .Vertical, 1)
    ui.line(&s, title, "Neko", .Title)
    ui.line(&s, body, "こんにちは")
    t: tty.Session
    _ = tty.draw(&t, &s, false)
}
```

For interactive macOS use, open a tty.Session and defer tty.close immediately.
Call resize on size changes. Redraw the full logical screen with begin, split,
line and list_row, then tty.draw with ANSI enabled. Keep a List in application
state and call visible after changing selected or resizing. Only changed cells
are emitted after the first frame. For another backend pass a synchronous
Sink to present. A rejected write forces a full repaint on retry.

Screen and Session have one owner each. Never copy a live value. Text is copied
into cells. Invalid UTF-8 rejects a line. Controls, unsupported widths and
clusters above 32 bytes become question marks. Width follows Odin's grapheme
iterator and can differ across terminals. Maximum 4096 per dimension and
1,048,576 cells. Hosts handle shutdown and signals.

## Development

[Implementation status and handover](docs/handover.md)

On macOS run `git submodule update --init --recursive`, then `mise run test`.
The suite checks debug and optimized builds, Lean properties for grid and
patch operations, and Quint traces replayed against the Odin renderer. It also
checks production package boundaries; run `mise run verify:packages` to check
them independently.
