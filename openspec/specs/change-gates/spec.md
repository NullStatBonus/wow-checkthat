# change-gates Specification

## Purpose
Checks the process rules in AGENTS.md by machine when a change moves from implementation to commit, push, tag and merge, so a rule holds whether or not the agent read it.

## Requirements

### Requirement: Gate facts describe the change against its base
The gate SHALL compare the working change with its base: the merge base of `HEAD` and `origin/main` on a developer machine, or the pull request base in CI. At commit, the staged files count as part of the change. Every rule reads only these facts, so the same tree and base always give the same result.

#### Scenario: Staged files count at commit
- **WHEN** a file under `CheckThat/` is staged but not yet committed
- **THEN** the facts list that file as changed

#### Scenario: Same input, same result
- **WHEN** the gate runs twice on the same tree and base
- **THEN** it gives the same messages and the same exit code

### Requirement: No active OpenSpec change at commit
The gate SHALL block a commit while a change folder other than `archive/` exists in `openspec/changes/`.

#### Scenario: Active change blocks the commit
- **WHEN** `openspec/changes/add-thing/` exists and the agent runs `git commit`
- **THEN** the commit does not run and the message names `add-thing` and the archive step

### Requirement: Version changes only with addon code
The gate SHALL warn, and not block, when a change alters a file under `CheckThat/` without raising the TOC version, so addon code can land while its version bump is held. The gate SHALL block a change that raises or alters the TOC version without altering a file under `CheckThat/` other than the TOC files, unless the change raises the version and addon code under `CheckThat/` (other than the TOC files) differs between the newest release tag reachable from the base (`v` and a digit, as in `v1.3.0`) and the change: that bump-only release commit is allowed. The gate SHALL block a change that changes the TOC version without raising it, with or without addon code, unless the new version equals the version of `CheckThat/CheckThat_Vanilla.toc` at that release tag (a revert of an unreleased bump); with no release tag it blocks. The warning for addon code without a bump lists the files beyond the TOC files. Both TOC files MUST carry the same version, and the changelog and contract rules still apply to a bump-only release.

#### Scenario: Addon code without a bump
- **WHEN** `CheckThat/Model/Run.lua` changed and both TOC versions equal the base
- **THEN** the gate warns and names the TOC files, and the commit is not blocked by this rule

#### Scenario: Tools-only change with a bump
- **WHEN** only `tools/ct.py` changed, the TOC version rose and no addon code changed since the last release tag
- **THEN** the gate blocks and says the version stays for a tools-only change

#### Scenario: Lowered version after held code
- **WHEN** addon code landed after the last release tag (version 1.3.0) and a later change sets both TOC versions from 1.3.0 to 1.2.0 or to 1.3.0-beta, with or without other addon changes
- **THEN** the gate blocks, says the version changed without rising and names the last released version

#### Scenario: Revert of an unreleased bump
- **WHEN** the last release tag holds version 1.3.0 and a change sets both TOC versions from an unreleased 1.4.0 back to 1.3.0
- **THEN** this rule does not block the change, with or without addon code in it

#### Scenario: Lowered version without a release tag
- **WHEN** the repository has no release tag and a change lowers the TOC version
- **THEN** the gate blocks and says there is no release tag

#### Scenario: Bump-only release after held code
- **WHEN** addon code landed after the last release tag and a later change raises both TOC versions, adds the changelog section and sets the contract version, with no other addon change
- **THEN** the gate does not block the change

#### Scenario: Bump with nothing since the last release tag
- **WHEN** a change raises the TOC version and no addon code under `CheckThat/` differs since the last release tag
- **THEN** the gate blocks

#### Scenario: Different TOC versions
- **WHEN** the two TOC files carry different versions
- **THEN** the gate blocks and names the file that differs

### Requirement: Changelog follows the version
The gate SHALL block a change that raises the version without a top `## <version>` section in `CHANGELOG.md`, and a change that adds a `## ` version section without raising the version. An edit inside an existing section without a bump SHALL give a warning only.

#### Scenario: Bump without a section
- **WHEN** the TOC version rose to 1.4.0 and the top CHANGELOG section is `## 1.3.0`
- **THEN** the gate blocks and names the missing `## 1.4.0` section

#### Scenario: Correction to a released entry
- **WHEN** only a line inside the `## 1.3.0` section changed and the version did not rise
- **THEN** the gate warns and does not block

### Requirement: Changelog entries keep the house format
In the new CHANGELOG section, the gate SHALL block an entry that does not start with `- New:`, `- Changed:`, `- Fixed:` or `- Removed:`, entries out of that order, and a sentence of more than 20 words.

#### Scenario: Long sentence
- **WHEN** a new entry has a sentence of 24 words
- **THEN** the gate blocks and quotes the first words of that sentence

### Requirement: Integration contract names the released version
The gate SHALL block a change that raises the version while the `checkthat:` line in `docs/agent-integration.md` names another version.

#### Scenario: Contract left behind
- **WHEN** the TOC version is 1.4.0 and `docs/agent-integration.md` says `checkthat: 1.3.0`
- **THEN** the gate blocks and names both versions

### Requirement: Addon logic changes come with a test change
The gate SHALL block a change that alters a `.lua` or `.xml` file under `CheckThat/`, outside `CheckThat/Libs/`, unless the same change adds or modifies a test: `tests/test_*.lua`, `tests/*helpers*.lua`, `tests/replay/*.lua`, `tools/test_*.py` or `plans/selftest.yaml`. A deleted test and any other file under `tests/` (a fixture) do not count.

#### Scenario: Code without a test
- **WHEN** `CheckThat/UI/Card.lua` changed and no test file changed
- **THEN** the gate blocks and names `CheckThat/UI/Card.lua`

#### Scenario: Code with a fixture only
- **WHEN** `CheckThat/UI/Card.lua` changed and the only change under `tests/` is `tests/fixtures/card.json` or a deleted `tests/test_card.lua`
- **THEN** the gate blocks and names `CheckThat/UI/Card.lua`

#### Scenario: Library update
- **WHEN** only files under `CheckThat/Libs/` and the TOC files changed
- **THEN** this rule does not block

### Requirement: Versioned schemas change only by addition
The gate SHALL block a change that removes a property, changes a property's type, or adds a name to a `required` list in `schema/*.json`, unless the same change raises the TOC major version.

#### Scenario: Removed key
- **WHEN** a property is removed from `schema/run-results.schema.json` and the major version is unchanged
- **THEN** the gate blocks and names the JSON path of the property

#### Scenario: Added optional key
- **WHEN** a new optional property is added to `schema/test-plan.schema.json`
- **THEN** this rule does not block

### Requirement: Docs follow commands and settings
The gate SHALL warn, without blocking, when `CheckThat/Core/Slash.lua` changed and `docs/commands.md` did not, or when `CheckThat/Core/Defaults.lua` or `CheckThat/Options/` changed and `docs/settings.md` did not.

#### Scenario: Slash change without docs
- **WHEN** `CheckThat/Core/Slash.lua` changed and `docs/commands.md` did not
- **THEN** the gate prints a warning and still passes

### Requirement: Verification stamp binds results to a tree
`make verify` SHALL run `make test` and `make check` and SHALL write `build/verify.json` only when both pass. The stamp MUST record the tree that was tested, the commit, the time and both exit codes. A failed run MUST remove any older stamp.

#### Scenario: Failing suite
- **WHEN** `make test` fails during `make verify`
- **THEN** no stamp exists afterwards

### Requirement: Push and tag need a current stamp
The gate SHALL block `git push` and `git tag` unless `build/verify.json` records the tree of `HEAD` and the change rules pass for `HEAD`. Files that are staged but not committed are not sent, so they MUST NOT count for a push or tag that runs without a commit.

#### Scenario: Edit after verification
- **WHEN** a file changed and was committed after the last `make verify`
- **THEN** `git push` is blocked and the message says to run `make verify`

#### Scenario: Staged files at push
- **WHEN** the stamp is for `HEAD`, a file that a rule would deny is staged but not committed, and the agent runs `git push`
- **THEN** the push is not blocked

### Requirement: Agent sessions run the gate
In a Claude Code session in this repository, a Bash command that runs `git commit` SHALL be blocked when the change rules give a `deny`. A command that runs `git push` or `git tag` SHALL be blocked when those rules give a `deny` or the stamp is not current. The block message MUST list each failed rule. When the hook cannot follow what a command line does, it SHALL judge the working copy as `git add -A` would stage it, on a temporary index, in the repository the step most likely runs in (the session repository when unsure). It MUST NOT pass such a line unjudged, fail on it, or change the real index. A command line that only reads (`git log --grep push`, `git stash push`, `git fetch origin tag v1.3.0`) SHALL pass without a judgment.

#### Scenario: Blocked commit
- **WHEN** the agent runs `git commit -m "x"` and a rule denies
- **THEN** the command does not run and the agent receives each denial message

#### Scenario: Staging the hook cannot replay
- **WHEN** the agent runs `git add "$f" && git commit -m x`, `git mv a b && git commit -m x`, `git checkout other -- a && git commit -m x`, `git merge --squash other && git commit -m x` or `git ls-files -m | xargs git add && git commit -m x`
- **THEN** the hook judges the commit as if `git add -A` ran first, and does not report that it could not run

#### Scenario: Git behind a command the hook does not know
- **WHEN** the agent runs `timeout 60 git push` or `eval "git push"`
- **THEN** the hook judges the line as a commit of the working copy and a push

#### Scenario: A shell reads a heredoc
- **WHEN** the agent runs `bash <<'EOF'` with `git push` in the body, or `bash <<< "git push"`
- **THEN** the hook judges the push; a heredoc that no shell reads stays data

#### Scenario: Read-only line while a change is active
- **WHEN** an OpenSpec change is active and the agent runs `git log --oneline | grep commit`, `ls .git/hooks | grep push` or `make test  # then git push`
- **THEN** the command runs

#### Scenario: Folder the line creates
- **WHEN** the agent runs `mkdir -p /tmp/t && cd /tmp/t && git init -q && git add . && git commit -m init` and `/tmp/t` is in no repository
- **THEN** the command runs, and the hook reports no error

#### Scenario: Gate cannot run
- **WHEN** conftest is not installed
- **THEN** the command is blocked and the message gives the install command

### Requirement: A push or tag after a command that moves HEAD asks
When a line runs `git pull`, `git rebase`, `git am`, `git merge` (not `--squash`), `git cherry-pick` or `git revert` (not `-n` or `--no-commit`) and then a push or tag (`git push`, `git tag`, `gh release create`) in the same repository, and the rules and the stamp pass for the tree from before the move, the hook SHALL NOT allow the call. It SHALL print one `PreToolUse` JSON object with `permissionDecision` `ask` and a reason that names the command and the push or tag, and exit 0, when `permission_mode` is `default`, `acceptEdits`, `plan` or `auto` and the input has no `agent_id`. In any other case it SHALL block with exit 2 and the same reason on stderr. A deny from a rule or a stamp SHALL stay a block. A hand-off to another worktree's gate SHALL pass its output through.

#### Scenario: Ask after a pull
- **WHEN** the line is `git pull && git push`, the stamp is for `HEAD` and the mode is `default` with no `agent_id`
- **THEN** the hook exits 0 and prints the ask object whose reason names `git pull` and the push

#### Scenario: Block where no person answers
- **WHEN** the same line comes in mode `bypassPermissions` or `dontAsk`, with no mode, or from a subagent
- **THEN** the hook exits 2 and prints the reason on stderr

#### Scenario: A deny stays a deny
- **WHEN** the stamp is stale or a rule denies, and the line is `git pull && git push`
- **THEN** the hook exits 2 with the deny and does not ask

#### Scenario: A command that does not move HEAD
- **WHEN** the line is `git merge --squash other && git commit -m x && git push` or `git cherry-pick -n abc && git commit -m x && git push`
- **THEN** the result is the same as without the squash or no-commit command

### Requirement: CI runs the gate on each pull request
CI SHALL run the change rules for each pull request against its base, and the job SHALL fail on any `deny`.

#### Scenario: Pull request with a tools-only bump
- **WHEN** a pull request raises the TOC version and changes only `tools/`
- **THEN** the `gates` job fails with the version message

### Requirement: Verification roles cannot change files
The repository SHALL define a verifier role and a reviewer role for Claude Code. Neither role MUST have a tool that edits or writes files. The verifier role runs `make verify` and reports its result and the stamp. The reviewer role reports findings against the change's specs and design.

#### Scenario: Verifier reports a failure
- **WHEN** the main session delegates to the verifier and a test fails
- **THEN** the verifier reports the failing test and makes no file change
