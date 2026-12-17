## Why
Varying simulated output against itself cannot catch shared drift. A build mismatch also hid field-level evidence (#539).

## What Changes
Retain anonymized observations from Era and Forever. Compare the checkout and packaged probe with these historical controls. Separate provenance differences from field differences in the combined report.

## Capabilities
### Modified Capabilities
- `probe-behavior` distinguishes regression evidence from same-build verification.

## Impact
Verification report format 10, toolkit checks, offline tests and documentation. No shipped addon changes.
