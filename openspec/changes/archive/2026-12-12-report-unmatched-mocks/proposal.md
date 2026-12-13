## Why
A mock without a matching rule returns nothing. That can look like an expected empty result and leave confidence HIGH (#535).

## What Changes
Count matched and unmatched mock calls by API and client. Limit confidence when the addon used an unmatched call.

## Capabilities
### Modified Capabilities
- `scenario-coverage` reports the source of mock answers for named tests and verified plan blocks.

## Impact
Runner diagnostics, confidence output, verification and the integration contract. No changes to addon files or mock matching.
