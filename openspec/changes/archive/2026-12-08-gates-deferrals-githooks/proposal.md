## Why

AGENTS.md asks for each deferral to be an issue named in `design.md` Non-Goals, and nothing checks it (#432). The change gates run in the Claude Code hook and in CI, but not for a commit or push made in a terminal, so CI is the first to catch it (#430).

## What Changes

- New fact `deferrals`: the lines of an archived `design.md` the change adds or modifies that defer work without an issue (a Non-Goals bullet with no `#<number>`, or "issue to open" or "open an issue" text).
- New warning G10 for each of them. It reports and does not block.
- Opt-in git hooks in `.githooks/` (`pre-commit`, `pre-push`) and `make hooks`, which sets `core.hooksPath`. `tools/gates.py pre-push` judges each ref the push sends: the rules on its commit and the stamp for its tree.
- No addon code changes, so no version bump.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-gates`: G10 warns about a deferral without an issue; opt-in git hooks run the gate before a commit and a push.

## Impact

`tools/gates.py`, `tools/test_gates.py`, `policy/gates.rego`, `policy/gates_test.rego`, `.githooks/`, `Makefile`, `docs/maintaining.md`, `AGENTS.md`. Players see no change.
