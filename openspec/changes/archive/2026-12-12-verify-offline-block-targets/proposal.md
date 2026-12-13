## Why

The verifier counted passing offline steps even if their TOC belonged to another addon or both client paths ran Era. It also discarded evidence about simulated answers (#529).

## What Changes

- Check the offline TOC paths against the actual target before executing the plan.
- Select the client interface in shared TOCs and use the same addon identity and CheckThat API as addon tests during verification.
- Include block confidence and measured calls in release checks.

## Capabilities

### Modified Capabilities

- `addon-verification` requires attributable evidence from any declared offline block.

## Impact

Verifier report format 7, Python CLI, Lua entry runner, tests and documentation. Existing player imports and game code stay unchanged.
