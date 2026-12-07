## Why

AGENTS.md states about 45 process rules, but only some have a test behind them. The rules that govern a change as a whole (version bump only for addon code, a changelog section only with a bump, no active OpenSpec change at commit, additive format changes, a test with each code change) depend on the agent reading and following them. The same session that writes the code also verifies it, and `/opsx:verify` is advisory. This change makes those rules machine-checked at the points where work moves from one role to the next.

## What Changes

- **Gate facts:** a new `tools/gates.py facts` command writes one JSON file that describes the change under review: changed paths against the merge base, TOC versions before and after, the top CHANGELOG section, the `checkthat:` version in `docs/agent-integration.md`, active OpenSpec changes, and keys removed or retyped in `schema/*.json`.
- **Gate rules in Rego:** `policy/gates.rego` turns the facts into `deny` (blocks) and `warn` (reports) messages. Conftest evaluates it. `policy/gates_test.rego` holds a unit test for each rule.
- **Verification stamp:** `make verify` runs `make test` and `make check`, and writes `build/verify.json` only when both pass. The stamp records the tree that was tested.
- **Roles:** `.claude/agents/verifier.md` (runs `make verify`, cannot edit files) and `.claude/agents/reviewer.md` (reads the change against its specs, cannot edit files). The main session stays the implementer.
- **Hook:** `.claude/settings.json` adds a PreToolUse hook. It runs the gate before `git commit`, and the gate plus the stamp check before `git push` and `git tag`.
- **CI:** a `gates` job runs the same rules on each pull request against its base.
- `.gitignore` keeps `.claude/` ignored except `settings.json` and `agents/`, so the roles and the hook are shared.
- No addon code changes, so no version bump.

## Capabilities

### New Capabilities

- `change-gates`: the machine checks that a change must pass before commit, push, tag and merge, the verification stamp, and the agent roles that produce and consume them.

### Modified Capabilities

None.

## Impact

New `tools/gates.py`, `tools/test_gates.py`, `policy/`, `.claude/settings.json`, `.claude/agents/`. Changed `Makefile` (`verify`, `gates`, conftest rule tests in `make test` when conftest exists), `.github/workflows/ci.yml` (pinned conftest, `fetch-depth: 0`, `gates` job), `.gitignore`, `AGENTS.md`, `CONTRIBUTING.md`, `docs/maintaining.md`. New developer dependency: conftest (not bundled by `install-skill`, `build-plugin` or `build-toolkit`). Players see no change.
