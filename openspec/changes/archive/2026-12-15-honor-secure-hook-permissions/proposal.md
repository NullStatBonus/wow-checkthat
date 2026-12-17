## Why
Hook coverage and the runner previously accepted hooks that the pinned API documentation explicitly prohibits.

## What Changes
Generate build-specific forbidden hook declarations and apply them to original level 9 client targets. Separate hook eligibility from API availability in coverage.

## Impact
Tests can detect prohibited hooks offline. Earlier levels keep their behavior.
