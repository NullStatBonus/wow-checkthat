## Why
Verification could accept a plan block that triggered a blocked action, left a frozen table changed or swallowed a secure callback error (#952).

## What Changes
Apply forced error and state checks to the level 9 block when verify-addon selects the target.

## Impact
The plan block in two-client verification. Standalone offline replay keeps its existing behavior.
