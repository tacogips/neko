# Neko handover · 2026-12-21

**Paused on main.** The library checkpoint is `a5085d5`. The Noko consumer
used `30bef5b` at the checkpoint. The subsequent change updated the production
import checks and build placement. The consumer can update its gitlink
after running its own terminal suite.

## Design and progress

- The host owns the event loop, commands, selection, exit and signal handling.
  Neko supplies the immediate-mode screen, clipped drawing, split layout,
  scroll visibility and terminal output. Keep application actions in Noko.
- [Grid](../grid.odin) owns cell data. Resize and redraw are bounded.
  Invalid UTF-8 is rejected. Unsupported widths, controls and clusters above
  32 bytes use a replacement glyph. The limit is 4096 per dimension and
  1,048,576 total cells. Terminal width conventions can differ.
- [List](../list.odin) keeps the selected row in view, including after a
  shrink. `cb2535f` covers signed origins and allocation rollback.
- [Renderer](../render.odin) presents changed cells to a synchronous sink.
  Failed output must force a repaint. `30bef5b` verifies retry and recovery.
- The [macOS terminal backend](../tty/terminal_darwin.odin) owns raw mode
  and restoration. Open one session and defer its close. `80df2a4` covers
  pending input before return to canonical mode. Never copy a live session.

## Last verified state

A full `mise run --jobs 1 test` passed on macOS with Odin dev-2026-12.
The grid and tty suites each passed six tests in debug and optimized
builds. Raven checked [Lean grid and patch properties](../proofs/Grid.lean)
and the [Quint frame model](../proofs/frame.qnt). The Odin driver replayed
the explicit failed-write retry and 100 generated traces with seed 12345.
Production imports were checked independently of verification code.

## Reproduce and resume

```sh
git submodule update --init --recursive
mise install
mise run --jobs 1 test
```

Use `mise run verify:packages` for the dependency check alone and
`mise run verify:formal` for the formal checks. Test output goes to a private
directory that Raven creates and removes. Keep generated files outside Git. The [usage example](../README.md)
shows screen ownership and the one-frame path.

Resume against a specific consumer requirement. Check real terminals for
width and keyboard differences, restoration after cancellation and resize
during a failed write before extending support. Only the Darwin backend
is implemented. Noko's provider selection, workflow views and end-to-end
terminal journeys remain consumer responsibilities.
