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

On macOS run `git submodule update --init --recursive` and `mise install`.
To set up Veil once per machine, run `mise run build:raven` followed by
`mise exec -- bin/raven veil install`. Then run `mise run test`.

The suite tests unoptimized builds with memory checks. `mise run test:release`
adds optimized ones. `mise run verify:formal` runs `raven verify` for the Lean
properties of grid and patch operations, all 45 states of the Quint frame model,
and its traces replayed against the Odin renderer.

The suite also checks production package boundaries; run `mise run verify:packages` to check
them independently. In a checkout with old `.raven` links run
`mise exec -- bin/raven builds unlink` once.

[Raven migration and verification](docs/migration/ravendone-neko.md)
