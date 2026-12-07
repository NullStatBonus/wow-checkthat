# Tasks

## 1. Backlog and setup

- [x] 1.1 File the backlog issues with `sh build/file-issues.sh` (it skips titles that exist) and replace each "Issue to open" in design.md with its number; verify with `gh issue view <n>` for each
- [x] 1.2 Change `.gitignore` to ignore `.claude/*` except `.claude/settings.json` and `.claude/agents/`; verify `git check-ignore -v .claude/skills/x .claude/settings.local.json` still ignores both and `git status` shows the new files once created

## 2. Gate facts

- [x] 2.1 Add `tools/gates.py facts` (standard library, Python 3.9): base from `$GATE_BASE` or `git merge-base HEAD origin/main`, changed paths including staged files, TOC versions at base and index, active OpenSpec changes, the `checkthat:` version; verify with `tools/test_gates.py` cases on temporary git repositories (staged file counts, unstaged edit does not, same input gives the same JSON)
- [x] 2.2 Add schema facts (`removed`, `retyped`, `newly_required` JSON pointers per `schema/*.json`); verify with tests for a removed key, a type change, a new required name and a new optional key
- [x] 2.3 Add CHANGELOG facts (top version, new heading added, entry prefixes in order, words per sentence split on `. ` before an upper-case letter); verify with tests including a sentence that contains `1.3.0.`
- [x] 2.4 Register `tools/test_gates.py` with `tools/run_py_tests.py` and mark the git-using cases as not fast if the runner's rule calls for it; verify `make test-py` and `make test-py-fast` both run or skip them as stated in `docs/maintaining.md`

## 3. Gate rules

- [x] 3.1 Write `policy/gates.rego` rules G1–G9 for the `change-gates` spec (active change, version with addon code, changelog section, changelog format, contract version, test with logic change, additive schemas as `deny`; changelog edit without bump and docs for commands and settings as `warn`); each message starts with its rule ID
- [x] 3.2 Write `policy/gates_test.rego` with a passing and a failing input for each rule, including the library-update and added-optional-key cases; verify `conftest verify --policy policy` passes, then break one rule, see its test fail for the expected reason, and restore it
- [x] 3.3 Add `make gates` (facts, then `conftest test`) and run `conftest verify` inside `make test` when conftest exists, else print one skip line; verify both paths by running with and without conftest on `PATH`
- [x] 3.4 Run `make gates` on this change's own tree and verify it passes with no version bump and no CHANGELOG edit

## 4. Stamp and hook

- [x] 4.1 Add `tools/gates.py stamp` and `make verify`: delete any old stamp, run `make test` and `make check`, write `build/verify.json` only when both pass; verify with a test that a failing command leaves no stamp and that the tree hash changes after an edit
- [x] 4.2 Add `tools/gates.py hook`: match `git commit`, `git push` and `git tag <name>` (not `-l`/`--list`), run the gate, check the stamp for push and tag, exit 2 with every message on stderr, fail closed when conftest or facts fail; verify with tests that feed hook JSON on stdin for each command shape, including `git status` and `git tag -l` passing through
- [x] 4.3 Add `.claude/settings.json` with the `PreToolUse` `Bash` hook; verify in a Claude Code session that `git commit` with an active OpenSpec change is blocked with the G1 message, then passes after archive

## 5. Roles

- [x] 5.1 Add `.claude/agents/verifier.md` (model sonnet; tools Bash, Read, Grep, Glob) that runs `make verify` and reports result and stamp without fixing; verify `/agents` lists it and a delegated run on a broken test reports the failure and changes no file
- [x] 5.2 Add `.claude/agents/reviewer.md` (model sonnet; tools Read, Grep, Glob, Bash) that follows `.claude/skills/openspec-verify-change/SKILL.md` and reports findings; verify `/agents` lists it with no Edit or Write tool
- [x] 5.3 Update CLAUDE.md (when to delegate to verifier and reviewer) and AGENTS.md (the gates, `make verify` before push, rules are in `policy/gates.rego`); verify each named file and command exists

## 6. CI and docs

- [ ] 6.1 Add the `gates` job to `.github/workflows/ci.yml` (`fetch-depth: 0`, pinned conftest, `GATE_BASE` from the pull request base) and install conftest in the `test` job; verify on a draft pull request that the job passes, and that a test branch with a tools-only TOC bump fails with the G2 message
- [x] 6.2 Document the gates, `make verify`, `make gates`, the roles and the conftest install in `CONTRIBUTING.md` and `docs/maintaining.md`; verify `make test` passes (including `NamedTools` and the command checks over the docs)
- [x] 6.3 Run `make verify` and verify the stamp records the final tree

## Workflow follow-up

- Archive with `/opsx:archive` without a version bump (tools-only change), then commit; the new hook runs on that commit.
