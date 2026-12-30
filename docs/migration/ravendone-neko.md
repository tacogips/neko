# Neko through raven commands, without the link `.raven`

Base commit `4b5c085`, which pins Raven `a3db4be`. Goals:

- (a) all formal work runs through raven commands, with no copied Python helper;
- (b) nothing uses the link `.raven`. Output goes to the directory that Raven names.

The task and configuration change was tried in a clean clone, in a path with a space. "Run" means observed there; "read" means taken from the source.

## 0. What does not apply

- Rust reference: none. The reference is the behaviour that the base commit describes.
- TLC and Apalache: no check starts them, before or after.
- Exported Lean code, generated bindings, `raven.model.json`, extractions, checked-in traces, exported oracles: none.
- Copies of Raven's tests, demo project or setup script: none. `git ls-files | grep -E 'build_paths|raven-setup|negative|stage[0-9]|^counter/|^replay/|^src/'` prints nothing.
- Mutation controls in the suite: none before, so none can be lost. Section 8 has the ones for this step.
- Hosted workflow and Riela prompts: none are tracked.
- New state or arithmetic: none, so no new model or proof.
- Neko in the lists of `raven-native.md`, `raven-verify.md` and `raven-direct-output.md`: it is not named there. The search in section 6 is the list.

## 1. Verified gap

| Gap | Where | Evidence |
| --- | --- | --- |
| **`mise run test` fails in a fresh clone.** `build:raven` starts `vendor/raven/cli/build_paths.py`, which the pinned Raven no longer has | `mise.toml:33` | run: exit 2, `can't open file` |
| The package check calls the same deleted file and demands the link | `.agents/skills/odin-package-design/scripts/deps.py:42-43`, `:67-114` | read |
| The first binary is written through the link | `mise.toml:34-35` | read |
| Four test commands write through the link | `mise.toml:54-55`, `:58-59` | read |
| Proof, typecheck, simulation and replay are separate commands inside `test`, and the replay program is built twice | `mise.toml:56-57`, `:60-68` | read |
| The model is only simulated | `mise.toml:68` | read |
| Java is installed for no check | `mise.toml:4` | run: the suite passes without the entry |
| README says the suite checks optimized builds; since `b74f240` only the release check does | `README.md:48` | read |
| No task `verify:formal` and no `raven.json`. Without it `tests/replay` is `unresolved` | `raven verify --list` | run |

## 2. User journey

```text
git clone https://github.com/tacogips/neko.git && cd neko
git submodule update --init --recursive
mise install
mise run test
```

This needs Veil once per machine. Without it the Veil check cannot pass, and Raven names the install command.
Afterwards `git status --short --ignored` names only `bin/` (run).

A checkout with old links keeps working. Until `mise exec -- bin/raven builds unlink` removes the links and keeps their
output (run), `git status` lists them, because `.gitignore` no longer names them.

## 3. Decisions and invariants

| What | Where |
| --- | --- |
| Raven binary | `bin/raven`, ignored |
| Test binaries | `$RAVEN_RUN_DIR` of `bin/raven builds run`: private to each run, removed on success, kept and named on failure |
| Models, traces, replay program | private directories that `raven verify` makes in its output |

1. No tracked file reads or writes `.raven` or `_apalache-out`. The exceptions are in section 6.
2. Only `mise.toml` names the place of the binary. The copied `deps.py` finds `bin/raven` by itself and asks it for the directory.
3. Two runs at once no longer share the names `grid-debug`, `grid-speed`, `tty-debug` and `tty-speed`.
4. Every check of the base commit still runs with the same model, invariant, samples, steps, seed and traces, and the same memory check.
5. All task names and the dependency of `test` on `verify:packages` stay.
6. The behaviour of the library does not change.
7. Commands say `bin/raven`, not `raven`. A `raven` on the PATH can belong to another project.

The unoptimized tests and Raven itself get an explicit `-o:none`. Without the flag Odin picks `-o:minimal`. `test:release` still adds `-o:speed` through `scripts/check_modes.py`.

## 4. Packages, API, ownership, failures

No public API, import or package boundary changes. No thread, handle, allocation or pointer is added.

The only production Odin change is a comment above `present` in `render.odin`. The gate demands a changed production file, and nothing in this step needs a change of code.
The comment tells an editor which model and replay judge the procedure. Review it as a comment and nothing more.

```odin
// proofs/frame.qnt states the retry rule for one cell. Raven checks every state of that
// model, and tests/replay compares this procedure with its traces.
```

| Case | Result |
| --- | --- |
| Submodule missing | `odin build` fails, and every dependent task stops |
| Raven cannot create its directory | `builds run` fails before the compiler starts |
| A test fails | the task fails. Raven keeps the run directory and prints it |
| Veil is not ready | the check does not pass. This is never a pass |

## 5. Models and proofs

| Check | Before | Now | Old verdict | New verdict |
| --- | --- | --- | --- | --- |
| `proofs/Grid.lean`, 7 theorems and the axiom audit | `raven lean prove` | part `proof` | proved (handover) | proved (run) |
| `proofs/frame.qnt`, typecheck | `raven quint check` | part `model` | passes | passes (run) |
| `safe`, 100 samples of 60 steps, seed 12345 | `raven quint test` | part `model` | no violation (run) | no violation (run) |
| `retryTest` | `quint test` | part `model` | passes | passes (run) |
| `safe`, every reachable state | none | part `check`, Veil | none | **holds, 45 states** (run) |
| replay of `retryTest` and 100 traces | two programs built, two calls | part `replay`, one program | accepted | accepted (run) |

The base suite does not start (section 1), so old verdicts are those of `docs/handover.md`, except where the old command was run by hand with the new binary.
The 100 traces of the old command and of `raven verify` are the same (run: all states compared, `#meta` left out).

**Expected number of states, derived without Quint.** Each step has 8 inputs: 4 glyphs, refused or not. A breadth-first search in Python, written from the transition rules, finds 45 states at a depth
of at most 3, all of them `safe`. Veil reports the same number. A different number means the model changed.

No verdict changed. Checks without a verdict: none. Remaining Java: none.

**Runs saved.** In one run of the suite: no Lean or Quint run, one build of the replay program. Veil adds one check: about 45 s the first time on a busy machine, then a few seconds with the cached checker. The rules in `AGENTS.md` save repeated runs between roles.

## 6. Files

Rule: every live use of the old place or of a deleted helper is replaced. The search is

```sh
git grep -n -I -E '\.raven|_apalache-out|build_paths|builds prepare|self-link|[Aa]palache|TLC|java|audit_axioms|codegen\.py|shrink\.py|run_dir\.py|raven-setup' -- ':!vendor'
```

Permitted after the change:

- `docs/migration/`: this file;
- one passage in `AGENTS.md` and one in `README.md` on removing old links;
- two lines in `deps.py`: `submodule.raven` is a section name, and `.raven/raven` is the old place of a binary, where the helper also looks. It is Raven's own file, copied unchanged.

| File | Change |
| --- | --- |
| `mise.toml` | section 7 |
| `raven.json` | new, section 7 |
| `.gitignore` | `/bin/` in place of `.raven` and `_apalache-out` |
| `.agents/skills/odin-package-design/scripts/deps.py` | copy of the file of the same path in `vendor/raven` (P12) |
| `.agents/skills/odin-package-design/SKILL.md` | two passages on the helper's output |
| `render.odin` | the comment of section 4 |
| `AGENTS.md`, `README.md`, `docs/handover.md` | new commands |

Not changed: `scripts/odin_paths.py` (scratch of the Odin compiler, no use of `.raven`), `scripts/check_modes.py`, `darwin_imports.py`, `tests/replay`, the proofs, the model and all tests.

## 7. Tasks

In `[tools]` delete the `java` line. Replace `build:raven` and `test` and add `verify:formal`. `verify:packages` and `test:release` stay as they are.

```toml
[tasks."build:raven"]
description = "Build the pinned Raven to the ignored bin/raven"
run = [
  "mkdir -p bin",
  "odin build vendor/raven/cli -o:none -out:bin/raven",
]

[tasks."verify:formal"]
description = "Lean proofs, Quint model and replay against the Odin renderer"
depends = ["build:raven"]
run = "bin/raven verify --jobs 2"

[tasks.test]
depends = ["verify:packages", "verify:formal"]
shell = "bin/raven builds run -- sh -e -c"
run = [
  'odin test . -vet -o:none -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true -out:"$RAVEN_RUN_DIR/grid-debug"',
  'extra=$(python3 -B scripts/check_modes.py extra) || exit 2; for mode in $extra; do odin test . -vet -o:$mode -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true -out:"$RAVEN_RUN_DIR/grid-$mode" || exit 1; done',
  'odin test tty -vet -o:none -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true -out:"$RAVEN_RUN_DIR/tty-debug"',
  'extra=$(python3 -B scripts/check_modes.py extra) || exit 2; for mode in $extra; do odin test tty -vet -o:$mode -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true -out:"$RAVEN_RUN_DIR/tty-$mode" || exit 1; done',
]
```

`raven.json`:

```json
{
  "version": 1,
  "models": {
    "proofs/frame.qnt": {"samples": 100, "traces": 100, "steps": 60, "seed": 12345, "verify": ["safe"]}
  },
  "replays": {
    "tests/replay": {"models": ["proofs/frame.qnt"], "flags": ["-vet"]}
  }
}
```

No task is removed. These steps leave the body of `test`:

| Step of the base commit | Line of `bin/raven verify --list` |
| --- | --- |
| `raven lean prove proofs/Grid.lean` | `proof        proofs/Grid.lean` |
| `raven quint check proofs/frame.qnt` | `model        proofs/frame.qnt (simulate 100x60, 1 run)` |
| `quint test ... --out-itf`, `odin build tests/replay`, replay of `retryTest` | the same `model` line, `build        tests/replay` and `replay       tests/replay (proofs/frame.qnt)` |
| `raven quint test proofs/frame.qnt safe 100 60 12345` | the same three lines |
| none | `check        proofs/frame.qnt (safe: veil)` |

The list must end with `5 parts, 0 skipped, 0 unresolved` and must not say `needs Java`.

## 8. Acceptance

| | Check | Expected |
| --- | --- | --- |
| A1 | fresh local clone in `$TMPDIR` with the change applied, `mise run --jobs 2 test` | exit 0. `git status --short --ignored` names `bin/` and no `.raven` or `_apalache-out` |
| A2 | in the log of A1 | 6 grid and 6 tty tests with bad-memory checks; both package checks; 5 parts passed, 0 failed, blocked, unresolved or skipped |
| A3 | `mise exec -- bin/raven quint verify proofs/frame.qnt --invariant safe` | exit 0, `holds safe: veil, 45 states` |
| A4 | in the clone: `bin/raven builds prepare`, `bin/raven verify --list`, `bin/raven builds unlink` | the same 5 parts with links; then both links are gone |
| A5 | the search of section 6 | only the permitted places |
| A6 | `cmp` of `deps.py` with the copy in `vendor/raven` | equal |

Mutation controls, each in a private copy:

| | Mutant | Must fail |
| --- | --- | --- |
| C1 | `proofs/frame.qnt`: `dirty'=false` for `dirty'=rejected` in `render` | `raven quint refute proofs/frame.qnt safe` exits 0 and `raven quint verify proofs/frame.qnt --invariant safe` exits 1, both with 2 states: a refused first frame counts as shown, so `last` is 0 while `glyph` is not |
| C2 | `render.odin`: remove `s.dirty = true` from the failure branch of `present` | `raven verify proofs/frame.qnt tests/replay`: `replay` fails at a `refuse` step of the first trace; build, model and Veil parts pass |
| C3 | `proofs/Grid.lean`: `if old != next` for `if dirty \|\| old != next` in `patch` | `raven verify proofs/Grid.lean` exits 1, since `repair` no longer holds |
| C4 | `tty/terminal_darwin_test.odin`: remove the first line `#+test` | the `deps.py tty` command of `verify:packages` exits 1 with `test source in production` |

A1 to A4 and C1 to C4 passed with a prototype in the design step. It had every change of sections 6 and 7 except the texts and the comment.

## 9. Instructions

After each edit run the workflow's `prebuild` type check. Do not repeat a formal run whose inputs did not change. The prototype is `design-prototype.patch` in the notes; compare, do not apply it blindly.

1. Edit `mise.toml` and `.gitignore` and add `raven.json` as in sections 6 and 7.
2. Run `mise run build:raven`, then `mise exec -- bin/raven veil install --check`. If it does not say `ready`, stop and report. Do not install, clean or move Veil.
3. Copy `deps.py` from `vendor/raven/.agents/skills/odin-package-design/scripts/`. In `SKILL.md` beside it replace the text from "The helper validates configured placement" to "for isolated runs." by:
   "The helper creates or finds the output directory with `raven home --create`. Inspect a conflict that Raven reports before retrying." Write "in the output directory" for "under .raven". Keep the platform and `#+test` passages, which Raven's copy lacks.
4. Add the comment of section 4 above the comment of `present` in `render.odin`.
5. `AGENTS.md`: replace the sentence "Use raven home for build outputs." and append the text of section 10. Keep the rest.
6. `README.md`, "Development": name `mise install`; say that Veil is installed once per machine with `mise exec -- bin/raven veil install` after `mise run build:raven`. Replace the sentence "The suite checks debug and optimized builds, ..." by:
   "The suite tests unoptimized builds with memory checks. `mise run test:release` adds optimized ones. `mise run verify:formal` runs `raven verify`: the Lean properties of grid and patch operations, all 45 states of the Quint frame model, and its traces replayed against the Odin renderer."
   Keep the sentence on `verify:packages`. Add: "In a checkout with old `.raven` links run `mise exec -- bin/raven builds unlink` once." Link this file.
7. `docs/handover.md`: leave the record of the checkpoint. In "Reproduce and resume" name `mise run verify:formal` for the formal work alone, and replace "Let Raven resolve storage." by "Test output goes to a private directory that Raven creates and removes."
8. Run A1 to A6 and C1 to C4, the workflow's safety check and `git diff --check`. Independent checks may run at the same time, at most two with Veil.
9. If this checkout has the links, run `mise exec -- bin/raven builds unlink`.
10. Write the notes: commands, exit codes and logs; the tables of sections 5 and 7; "remaining Java: none"; "checks without a verdict: none"; the runs saved; section 11 and the open points of section 13.

## 10. Text for `AGENTS.md`

```markdown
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
```

## 11. Consumers

Found by a read-only `git grep` in the tracked files of the neighbouring projects.

| Consumer | How it uses Neko | What changes with the new pin |
| --- | --- | --- |
| Noko (`vendor/neko`, pin `30bef5b`) | `odin/tui` and its test consumers import `neko` and `neko/tty` as sources; its package checks name the directory | nothing. It calls no task or script of Neko, and its own `.raven` is not touched |
| Emaki, `scripts/riela_codex_followup.py`, entry `neko-input` | a generated workflow runs `mise run build:raven` in a Neko checkout and then `.raven/raven builds run` | start `bin/raven` and do not expect a `.raven` in the checkout. `scripts/test_riela_codex.py` has a stand-in at the old place |
| riela-packages, `odin-followup-neko-input` | a published copy of that generated workflow | generate it again after the change in Emaki |

The workflow in Emaki cannot build the present base commit either, because `build:raven` fails there.

## 12. Gekko gaps

None. This step adds no drawing, window or input code.
Duplicates: `deps.py` is the same file in Raven and the projects that use it, and `scripts/check_modes.py` and `scripts/odin_paths.py` are shared by copying. This step takes Raven's version of `deps.py` unchanged.

## 13. Left open

- `lean-odin` is a tracked link without a user: `raven verify` passes its list, build, model and replay parts without it (run). The gate refuses deleted files, so it stays. The operator can remove it.
- Two `mise run` calls at once in one checkout both write `bin/raven`. At the base commit both wrote `.raven/raven`.
- `raven init --check` reports a missing `quint-odin/`. That is expected: the replay imports `vendor/raven/quint-odin`, and one program must use only one copy.
- A tool install on an empty machine, Linux and the release check were not run.
- Defects of Raven: none found.

## 14. Implementation verification

On macOS arm64, A1–A6 passed against the implemented changes. The offline local
clone used the pinned submodule and the installed toolchain. Both native suites
passed six tests with memory checking, both package checks passed, and formal
verification passed five parts. Veil confirmed 45 reachable states. With the
legacy links present, Raven listed the same parts. The unlink command removed
both links.

C1 exposed the expected violation in both engines. Veil returned the expected
two-state counterexample. The Rust simulator returned an eight-state witness
with seed 42, compared with the two-state witness in the design run. The
violation and exit statuses agreed. C2 failed only at replay, at the first
trace's `refuse` step. C3 failed at `repair`. C4 reported
`test source in production`. The workflow prebuild checks and the Odin safety
scan passed. Empty-machine installation, Linux and the release check remain open.
