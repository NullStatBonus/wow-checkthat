## Why
Level 8 and 9 relative TOCs could lose observed calls because the source prefix differed from the compiled path (#536).

## What Changes
Share the TOC loader's path folding with diagnostic attribution.

## Capabilities
### Modified Capabilities
- `scenario-coverage` accounts for relative source paths.

## Impact
Offline diagnostic attribution and tests only.
