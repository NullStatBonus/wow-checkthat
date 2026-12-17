## Why

Running the verifier from a staging folder leaves the actual distribution untested for both client paths. The reports also disappear after CI (#526).

## What Changes

- Verify the exact toolkit archive in CI and release validation.
- Retain the offline report and matching import and guide as workflow artifacts.

## Capabilities

### Modified Capabilities

- `addon-verification` covers the distributed archive.

## Impact

Maintainer tooling, CI, release workflow, tests and publishing documentation. No game code or version changes.
