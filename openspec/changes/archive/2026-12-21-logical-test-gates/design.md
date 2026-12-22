# Design

## Context

`main` accepts only pull requests whose `test` check passed on the current merge candidate. A working branch that is broken harms nobody.

## Goals

Test each change once, at the point where a failure matters. Keep the full test of the exact tree for a release.

## Non-Goals

- None.

## Decisions

The hook reads the command before git runs it, so it exempts a push only when the line names `origin` and working branches and no option, setting or earlier command can add a ref. Anything else keeps the stamp. The Git hook reads the refs that git sends.

The gate no longer asks GitHub for the ruleset. The ruleset on `main` protects the merge.

The mutation job is commented out, not deleted, so it can return when its samples are stable.

## Risks

- Weak tests are easier to miss without the mutation job. Reviewers run `make mutate` when addon logic changes.
- If the ruleset on `main` is removed, broken code on a branch could be merged without a full test.
- A stamp covers `HEAD`. `git tag v1 <older commit>` still passes with it, as before. The release workflow tests the tagged commit.
