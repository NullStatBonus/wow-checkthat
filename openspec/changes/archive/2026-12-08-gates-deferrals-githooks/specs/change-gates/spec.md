# Spec Delta

## ADDED Requirements

### Requirement: Deferrals name an issue
The gate SHALL warn, without blocking, for each line of an archived `design.md` that the change adds or modifies and that defers work without an issue: a top-level bullet in a section whose heading holds "Non-Goals" with no `#<number>` on its lines, or a line that says "issue to open" or "open an issue".

#### Scenario: Non-Goals bullet without an issue
- **WHEN** a change archives a `design.md` whose Non-Goals has the bullet `- Later work.`
- **THEN** the gate prints a G10 warning with the file and line, and still passes

#### Scenario: Deferral with an issue
- **WHEN** the Non-Goals bullet is `- Tracked work (#12).`
- **THEN** G10 does not warn

#### Scenario: Issue number on a wrapped line
- **WHEN** the bullet is `- Wrapped work,` and its indented next line holds `#13`
- **THEN** G10 does not warn

#### Scenario: Untouched design
- **WHEN** the change does not add or modify an archived `design.md`
- **THEN** no `design.md` is read for G10

### Requirement: Optional git hooks run the gate
The repository SHALL provide `pre-commit` and `pre-push` hooks in `.githooks/` and a `make hooks` target that sets `core.hooksPath` to them. The `pre-commit` hook SHALL run the change rules on what the commit records. The `pre-push` hook SHALL, for each ref the push sends, run the change rules on its commit and require a verification stamp for its tree.

#### Scenario: Terminal commit with an active change
- **WHEN** `make hooks` ran and a commit made in a terminal holds an active OpenSpec change
- **THEN** git refuses the commit with the G1 message

#### Scenario: Push without a stamp
- **WHEN** `make hooks` ran and `git push` sends a commit whose tree has no verification stamp
- **THEN** git refuses the push and names the ref and the stamp problem

#### Scenario: Deleted ref
- **WHEN** the push only deletes a remote ref
- **THEN** the `pre-push` hook passes
