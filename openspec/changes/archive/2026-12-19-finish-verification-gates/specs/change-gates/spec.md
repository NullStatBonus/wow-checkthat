## MODIFIED Requirements

### Requirement: Push and tag need a current stamp
Except for the protected feature push in the optional Git hook, the gate SHALL block `git push` and `git tag` unless `build/verify.json` records the tree of `HEAD` and the change rules pass for `HEAD`. Files that are staged but not committed are not sent, so they MUST NOT count for a push or tag that runs without a commit.

#### Scenario: Edit after verification
- **WHEN** a file changed and was committed after the last `make verify`
- **THEN** `git push` is blocked and the message says to run `make verify`

#### Scenario: Staged files at push
- **WHEN** the stamp is for `HEAD`, a file that a rule would deny is staged but not committed, and the agent runs `git push`
- **THEN** the push is not blocked

### Requirement: Optional git hooks run the gate
The repository SHALL provide `pre-commit` and `pre-push` hooks in `.githooks/` and a `make hooks` target that sets `core.hooksPath` to them. The `pre-commit` hook SHALL run the change rules on what the commit records. The `pre-push` hook SHALL, for each ref the push sends, run the change rules on its commit and require a verification stamp for its tree unless the single protected feature push exception applies.

#### Scenario: Terminal commit with an active change
- **WHEN** `make hooks` ran and a commit made in a terminal holds an active OpenSpec change
- **THEN** git refuses the commit with the G1 message

#### Scenario: Push without a stamp
- **WHEN** `make hooks` ran and `git push` sends a commit outside the exception whose tree has no verification stamp
- **THEN** git refuses the push and names the ref and the stamp problem

#### Scenario: Deleted ref
- **WHEN** the push only deletes a remote ref
- **THEN** the `pre-push` hook passes

#### Scenario: One protected feature branch
- **WHEN** Git sends only the current non-release feature branch to the same branch on the canonical origin, based on current main, with a verified mandatory PR and a strict GitHub Actions test requirement
- **THEN** the Git hook MAY defer the full suite to the PR while still enforcing the local change rules
- **AND** tags, releases, direct pushes to main, mixed updates, ambiguous destinations and unconfirmed protection SHALL retain the stamp requirement
