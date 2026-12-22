# Proposal

## Why

Each push from Claude Code needed a full local `make verify`, about 20 minutes, and the pull request then ran the same suites. The exemption for feature branches worked only in the opt-in Git hook. Sampling noise in the mutation job failed pull requests.

## What changes

- Need the verification stamp only for tags, `main` and pushes that do not plainly go to a working branch.
- Remove the GitHub ruleset lookup and rule G11, which that exemption used.
- Refuse a release tag that is not on `main`.
- Stop a pull request's CI run when a new push replaces it.
- Comment out the mutation job.
- List which tests to run for which files.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `change-gates` needs the stamp only where the full suite is not run by a pull request.

## Impact

Developer tooling, agent guidance, policy and CI only. No change to the addon, plan format or package version.
