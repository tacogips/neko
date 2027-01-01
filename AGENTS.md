Use Odin dev-2026-12. Keep application state out of Neko. Add dependencies
as git submodules. Specify bounds and transitions before implementation,
verify with Lean and Quint through Raven, then run mise run test on macOS.
Use scripts/odin_paths.py to resolve a checkout-specific root before changing
HOME. Use mktemp -d "$root/run.XXXXXXXX" there for TMPDIR, TMP and TEMP.
Remove only your own private run on exit.
Use the odin-package-design skill for package boundary work.

Checks compile without `-o:speed`. Only the release check, `mise run test:release` (`ODIN_CHECK_RELEASE=1`), adds it.
Take modes from scripts/check_modes.py, never from a private list.

## Models

- `mise run verify:formal` runs every proof, model and replay. `mise exec -- bin/raven verify --list`
  shows the plan. Use `bin/raven`: a `raven` on the PATH can belong to another project.
- What must hold: `mise exec -- bin/raven quint verify MODEL --invariant NAME`. What must be
  violated, a witness or a mutant: `mise exec -- bin/raven quint refute MODEL NAME`.
- Exit 0 is the expected verdict, 1 the opposite, 2 usage, 3 no verdict. Exit 3 is never
  a pass. A changed verdict is a finding: report it, do not adjust the model.
- At most two heavy searches at once, three minutes each.
- `bin/raven veil install --check` must say `ready`. Installing Veil is a step of the machine,
  not of this project. Do not set RAVEN_VEIL_HOME here.

## Fewer runs

- While coding: `odin check` and the tests of the changed package.
- Part finished: only its models and proofs, with `mise exec -- bin/raven verify PATH`.
- Review: read the logs. Repeat only what is missing, failed or outdated.
- Same inputs, options and Raven commit already passed: reuse the result.
- Complete test suite: once, before the merge.

## Output

`mise run build:raven` builds the pinned Raven to the ignored `bin/raven`.
Write disposable files to `$RAVEN_RUN_DIR` below `bin/raven builds run -- PROGRAM`.
Write lasting output to the directory that `bin/raven home --create` prints. Quote both paths.
Capture that directory before changing HOME, or set RAVEN_BUILD_ROOT to an absolute parent.
In a checkout with old `.raven` links run `mise exec -- bin/raven builds unlink` once.

## Time budget

A slow check is a defect of the check. On an otherwise idle machine the complete
test takes at most 30 minutes, at most 10 when nothing changed, and one task at
most 5. When a check exceeds this, measure what its time is spent on and remove
work before running more of it in parallel. State the cause in the report.

- After a failure repeat only the checks that failed or whose inputs changed. A
  script or agent workflow that retries follows the same rule.
- Every model and proof runs through one `raven verify`, never one after another
  in a list of commands, and never again in a second task.
- Compile a package once for each set of compile-time flags and select its tests
  at run time.
- Injected faults prove that a check can fail. Run them when that check changed,
  on request, and before a release, not in the complete test.
- Count whole test runs, builds and agents of all checkouts together when choosing
  how many run at once. A large Odin build uses every core and several gigabytes.
- One whole test of a repository at a time on a machine. An agent never starts one
  to prove its own change, and it leaves no process behind.
- Before the whole test look for fault controls whose text the change removed. This
  takes seconds, and the whole test would find them an hour later.
- Take the number and names of tests from the source. Never write a fixed count
  that every new test has to change.
- Run the complete test of a joined branch before the next branch is joined.
- A whole test reports failures while it runs. Do not call a running test clean
  because its log shows none yet.
- The commit message of a repair has lines `Problem:`, `Cause:`, `Fix:` and
  `Checked:`, with numbers before and after and with what was not checked.
