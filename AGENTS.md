Use Odin dev-2026-12. Keep application state out of Neko. Add dependencies
as git submodules. Specify bounds and transitions before implementation,
verify with Lean and Quint through Raven, then run mise run test on macOS.
Use scripts/odin_paths.py to resolve a checkout-specific root before changing
HOME. Use mktemp -d "$root/run.XXXXXXXX" there for TMPDIR, TMP and TEMP.
Remove only your own private run on exit. Use raven home for build outputs.
Use the odin-package-design skill for package boundary work.

Checks compile without `-o:speed`. Only the release check, `mise run test:release` (`ODIN_CHECK_RELEASE=1`), adds it.
Take modes from scripts/check_modes.py, never from a private list.
