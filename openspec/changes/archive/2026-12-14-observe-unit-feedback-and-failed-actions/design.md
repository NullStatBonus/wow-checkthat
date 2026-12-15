## Context
Pinned event catalogs define payloads. Existing providers already own the related state.

## Goals
Make state visible to callbacks, retain staged edits on failure and preserve legacy combo fixtures.

## Decisions
Apply secret restrictions before building unit payloads. Resolve combo targets by GUID. Model failures only when requested. Notify chat observers after layout changes.

## Risks
Chat producers and timing are inferred from stock consumers. Exact native ordering remains unmeasured.

## Non-Goals
Live timing calibration and remaining inventory work stay under #545 and #547.
