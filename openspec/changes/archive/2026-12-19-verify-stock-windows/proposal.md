## Why

A successful load can leave an addon without its host window. A frame with the right name can also lack its scripts or route clicks to a stale child. #1039 asks which windows an author can rely on for each supported client.

## What changes

- Inventory the pinned Blizzard UI sources and join them with client and addon evidence.
- Test real stock interactions, including dependent controls and ordinary resize handlers (#1035).
- Publish a searchable matrix and fail the pinned check when evidence drifts.

## Capabilities

### New capabilities

### Modified capabilities

- `ui-source-calibration` — Require attributable, repeatable evidence for stock window support.
- `offline-entry-runner` — Propagate ordinary resize callbacks to child layouts.

## Impact

Level 9 simulator, developer examples, pinned CI, browser checks and author documentation. No change to the addon, plan schema or saved data.
