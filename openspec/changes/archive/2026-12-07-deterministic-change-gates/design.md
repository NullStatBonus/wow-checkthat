## Context

See proposal.md for the motivation. Today the deterministic checks are `make test`, `make check` and the release tag check, plus tests that back some AGENTS.md rules (`test_layers`, `test_locale`, `test_readme`, `NamedTools`, the `doc` number in `docs/agent-integration.md`). Nothing checks a change as a whole against its base. No Claude Code hook, permission rule or agent role exists, and `.gitignore` ignores all of `.claude/`. CI checks out one commit (`fetch-depth` default), so it cannot diff against the base today. The `.venv` Python is 3.9.

## Goals / Non-Goals

**Goals:**
- One fact extractor and one rule set, used the same way by the agent hook, `make gates` and CI.
- A clear split between roles that judge (implementer, reviewer) and steps that decide (gate, stamp).
- Each rule unit-tested apart from git.

**Non-Goals:**
- Git hooks for commits made in a terminal. The CI job is the backstop. (#430)
- Rules about the order of events beyond the stamp's tree hash. (#431)
- Checking that a deferral names an issue. (#432)
- A role-permission engine such as Cedar. Claude Code's per-agent tool lists cover the two roles.
- Any Jev or model call inside the gate. Gate results stay deterministic.
- Later work built on these gates, each its own change:
  - #433 Rules-first workflow: checks written and locked before code
  - #434 Compatibility: test against files real releases wrote
  - #435 Compatibility: lock file for everything players and tools rely on
  - #436 Player text: check game strings against the DESIGN.md wording rules
  - #437 Docs: check that settings and command docs match the code
  - #438 Budgets: saved data size and background work
  - #439 Mutation check on changed files in CI
  - #440 Plans: one instruction per Do line and one result per Expect line
  - #441 Card: checkboxes for a single action and for Expect lines
  - #442 Plans: each Expect line names its proof; fully checked steps are auto
  - #443 Replay: fail a step that waits for a press when its checks are met
  - #444 Card: background steps that finish whenever their proof appears

## Decisions

**Facts in Python, rules in Rego.** `tools/gates.py` (standard library only, Python 3.9) runs git and reads files, then writes `build/gate-facts.json`. `policy/gates.rego` holds only `deny` and `warn` rules over that JSON. Each rule carries an ID (`G1`…`G9`) that matches its message.
- Alternative: rules in Python next to the facts. No new dependency, but the rules mix with git and file code and are harder to read as a list. Rejected for the gate layer; Python stays for facts.
- Alternative: Cedar. It decides one request at a time against entities, so every diff fact would have to become an entity attribute first, and it has no rule-message output to explain a block. It fits a permission matrix, which this change does not need.
- Conftest runs the rules (`conftest test --policy policy build/gate-facts.json`) and their tests (`conftest verify --policy policy`). It prints `deny` and `warn` separately and exits 1 only on `deny`.

**Base and staged files.** The base is `git merge-base HEAD origin/main`, or `$GATE_BASE` (CI sets the pull request base SHA). Changed paths are `git diff --name-status <base>` plus `git diff --cached --name-status`. "Before" values (TOC version, schemas, CHANGELOG) come from `git show <base>:<path>`, and "after" values come from the index (`git show :<path>`), so unstaged edits do not count at commit.

**Schema facts.** `gates.py` walks each `schema/*.json` at base and index and lists `removed`, `retyped` and `newly_required` JSON pointers. G7 denies when any list is non-empty, unless the TOC major version rose.

**Changelog facts.** The top section's version, whether a new `## ` heading was added, and each new entry's prefix and the word count of each sentence (split on `. `). Counting stays in Python; Rego only compares numbers.

**Stamp.** `make verify` runs `make test` and `make check`, then `gates.py stamp`. It computes the tree of the working copy with a temporary index (`GIT_INDEX_FILE=<tmp> git add -A && git write-tree`) and writes `build/verify.json`: `tree`, `head`, `time`, `test`, `check`. It deletes any older stamp first, so a failure leaves none. `build/` is already ignored.

**Hook.** `.claude/settings.json` adds a `PreToolUse` hook for the `Bash` tool: `python3 tools/gates.py hook`. It reads the tool input from stdin and acts only when the command runs `git commit`, `git push`, or `git tag` with a tag name (not `-l` or `--list`). It runs the gate and, for push and tag, compares the stamp's `tree` with `HEAD^{tree}`. On a `deny`, a missing conftest or a fact error, it writes the messages to stderr and exits 2, which blocks the call and returns the messages to the agent. It fails closed.

**Roles.** `.claude/agents/verifier.md` (model `sonnet`, tools `Bash`, `Read`, `Grep`, `Glob`) runs `make verify` and reports the result and the stamp; it does not fix. `.claude/agents/reviewer.md` (model `sonnet`, tools `Read`, `Grep`, `Glob`, `Bash`) follows `openspec-verify-change` and reports findings. Neither has `Edit` or `Write`. The main session stays the implementer and decides what to change. CLAUDE.md names when to delegate to each.

**CI.** A `gates` job in `ci.yml` checks out with `fetch-depth: 0`, installs a pinned conftest release, sets `GATE_BASE` to the pull request base SHA, and runs `make gates`. `make test` runs `conftest verify` when conftest exists and prints a skip line otherwise; CI installs it in the `test` job too, so the rule tests always run there.

**Approved choices.** The hook fails closed when conftest is missing. `.claude/settings.json` and `.claude/agents/` are shared in Git. The agent has no override: a false block is fixed in the rule and its test, and a person can still commit from a terminal.

## Risks / Trade-offs

- [A command shape the hook does not match, such as a script that calls git] → The CI job runs the same rules, so a missed local block still fails the pull request.
- [Conftest missing on a developer machine blocks agent commits] → Intended: the message gives the install command. Terminal commits are not affected.
- [A rule blocks valid work, such as a large library update] → Each rule has a test with the allowed case. A false block is fixed in the rule and its test, not bypassed. A person can still commit from a terminal.
- [Sentence splitting on `. ` miscounts a sentence with a version number such as "1.3.0."] → Count only on `. ` followed by an upper-case letter. A test covers a version number.
- [The stamp goes stale on every edit, so push needs a full `make test`] → This matches the existing AGENTS.md rule ("Run `make test` before you push"). It now runs once and is not repeated.
- [A new language (Rego) in a Lua and Python repository] → The rules stay short and each has a test. Conftest is a developer tool only and is never bundled.

## Migration Plan

Nothing migrates. The change is tools-only, so no version bump. Roll back by reverting the commit. The hook stops when `.claude/settings.json` is removed.
