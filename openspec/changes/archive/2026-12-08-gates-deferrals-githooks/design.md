## Context

The change gates read facts from `tools/gates.py` and judge them with `policy/gates.rego`. They run in the Claude Code PreToolUse hook and in the `gates` CI job.

## Goals

- Report a deferral in an archived `design.md` that names no issue (#432).
- Let a maintainer run the gate in git itself, by choice (#430).

## Non-Goals

- The hook limits tracked in #458 stay as they are.

## Decisions

- G10 warns and does not block. A Non-Goals bullet can be a plain "not doing", and a false block would stop a commit for prose.
- Only an archived `design.md` that the change adds or modifies is read, so an old design is judged only when it is touched. An active change already blocks under G1.
- A top-level bullet (`- ` or `* ` at the start of the line) counts in a section whose heading holds "Non-Goals" (`## Goals / Non-Goals` is used by older designs), down to the next heading of its level or above. An indented line belongs to the bullet above, so an issue number there counts. `- None.` is no deferral. Lines in a code fence are skipped.
- The git hooks are opt-in (`make hooks`). Inside Claude Code the commit is then judged twice; the cost is one conftest run.
- `pre-push` judges each ref the push sends (stdin), not only `HEAD`: the rules on a fresh index of that commit, with `GATE_BASE` or the merge base of the commit and `origin/main` as base, and a stamp for its tree. A deleted ref sends no commit and is skipped. A tag push is judged as its commit; `git tag` has no git hook.
- The hooks exit 0 when `tools/gates.py` is missing, so an older checkout with `core.hooksPath` set still commits. They use `python3`, else `python` (Windows).
- A push of an older commit (an old tag) needs a stamp for that tree, and a commit with no merge base with `origin/main` cannot be judged (exit 2). Both block; `--no-verify` is the way past, and CI still judges the pull request.
