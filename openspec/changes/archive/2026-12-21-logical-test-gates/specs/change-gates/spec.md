## MODIFIED Requirements

### Requirement: Push and tag need a current stamp
The gate SHALL block `git push` and `git tag` when the change rules fail for `HEAD`. It SHALL also block them unless `build/verify.json` records the tree of `HEAD`, except for a push that the line plainly sends only to working branches on `origin` (`feature/`, `feat/`, `fix/`, `docs/`, `perf/`, `refactor/`, `test/`, `chore/`, `build/`, `ci/`). A push to `main`, a push that can send a tag and a push the hook cannot read SHALL need the stamp. Files that are staged but not committed are not sent, so they MUST NOT count for a push or tag that runs without a commit.

#### Scenario: Edit after verification
- **WHEN** a file changed and was committed after the last `make verify`
- **THEN** `git push origin main` and `git tag v1` are blocked and the message says to run `make verify`

#### Scenario: Staged files at push
- **WHEN** the stamp is for `HEAD`, a file that a rule would deny is staged but not committed, and the agent runs `git push`
- **THEN** the push is not blocked

#### Scenario: Working branch
- **WHEN** no stamp exists, the change rules pass and the agent runs `git push -u origin fix/example`
- **THEN** the push is not blocked

#### Scenario: Push that may reach more than a working branch
- **WHEN** no stamp exists and the line is `git push origin :`, `git push --follow-tags`, `git switch main && git push` or `git config remote.origin.push HEAD:main && git push`
- **THEN** the push is blocked

### Requirement: Optional git hooks run the gate
The repository SHALL provide `pre-commit` and `pre-push` hooks in `.githooks/` and a `make hooks` target that sets `core.hooksPath` to them. The `pre-commit` hook SHALL run the change rules on what the commit records. The `pre-push` hook SHALL, for each ref the push sends, run the change rules on its commit and require a verification stamp for its tree unless the remote ref is a working branch.

#### Scenario: Terminal commit with an active change
- **WHEN** `make hooks` ran and a commit made in a terminal holds an active OpenSpec change
- **THEN** git refuses the commit with the G1 message

#### Scenario: Push without a stamp
- **WHEN** `make hooks` ran and `git push` sends a commit to `main`, a tag or another branch that is not a working branch, and its tree has no verification stamp
- **THEN** git refuses the push and names the ref and the stamp problem

#### Scenario: Deleted ref
- **WHEN** the push only deletes a remote ref
- **THEN** the `pre-push` hook passes

#### Scenario: Working branch and tag together
- **WHEN** one push sends `fix/example` and a tag, and no stamp exists
- **THEN** git refuses the push and names only the tag

### Requirement: Agent sessions run the gate
In a Claude Code session in this repository, a Bash command that runs `git commit` SHALL be blocked when the change rules give a `deny`. A command that runs `git push` or `git tag` SHALL be blocked when those rules give a `deny`, or when it needs the stamp and the stamp is not current. The block message MUST list each failed rule. When the hook cannot follow what a command line does, it SHALL judge the working copy as `git add -A` would stage it, on a temporary index, in the repository the step most likely runs in (the session repository when unsure). It MUST NOT pass such a line unjudged, fail on it, or change the real index. A command line that only reads (`git log --grep push`, `git stash push`, `git fetch origin tag v1.3.0`) SHALL pass without a judgment.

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

## ADDED Requirements

### Requirement: A release comes from main
The release workflow SHALL stop before its tests when the pushed tag is not on `main`.

#### Scenario: Tag on a branch
- **WHEN** a tag is pushed for a commit that `main` does not contain
- **THEN** the workflow fails and publishes nothing
