# Proposal

## Why

A copied RowCheck pilot can bypass the 11 fault checks (#992). A matching older run can also look like evidence from the candidate version (#567).

## What Changes

Run the existing faults against copies using the same compiled pilot plan. Identify matching writer versions and allow a release reviewer to require them on both clients.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `addon-verification` checks the submitted pilot and identifies run provenance.

## Impact

Offline tools, tests and publishing guidance. Existing private comparisons remain available.
