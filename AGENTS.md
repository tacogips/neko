Use Odin dev-2026-12. Keep application state out of Neko. Add dependencies
as git submodules. Specify bounds and transitions before implementation,
and verify with Lean and Quint through Raven on macOS in the stages below.
Use scripts/odin_paths.py to resolve a checkout-specific root before changing
HOME. Use mktemp -d "$root/run.XXXXXXXX" there for TMPDIR, TMP and TEMP.
Remove only your own private run on exit. Use raven home for build outputs.
Use the odin-package-design skill for package boundary work.

Checks compile without `-o:speed`. Only the release check, `mise run test:release` (`ODIN_CHECK_RELEASE=1`), adds it.
Take modes from scripts/check_modes.py, never from a private list.

## When to verify

Check the idea early and the whole project once. Do not run the complete
`mise run test` after every change.

1. **Design.** For a new or changed state machine, write the Quint model and its
   invariant, simulate it, then model check it. For a verified algorithm, write
   the Lean theorem to be proved. Do this before writing the Odin code: a wrong
   model costs minutes here and a rewrite later.
2. **While coding.** Run `odin check` on the changed package, its own tests, and
   the safety or package checks of this file that apply.
3. **When a part is finished.** Run only the models and proofs of that part, and
   replay its traces against the real Odin code.
4. **Final version, before a merge or release.** Run the complete `mise run test`
   once. Repeat it if anything it checks changes afterwards; a change to prose
   alone needs no repeat.

An intermediate review runs the checks of the change, not the complete test. Name
the checks left for stage 4 in the report. If a change reaches shared code, also
run the tests of the packages that import it.

Use models and proofs where they pay off: several states, concurrency, recovery
after a crash, and calculations that must be exact. Plain commands, formatting
and configuration need ordinary tests only.
