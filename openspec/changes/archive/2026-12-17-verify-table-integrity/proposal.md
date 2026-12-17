## Why
A test could leave a frozen table changed or retain a forbidden secret key and still pass verification by omitting the clean check (#950).

## What Changes
Run both existing table checks before teardown during forced verification.

## Impact
Author verification and seeded runs at level 9. Ordinary tests keep their explicit clean checks.
