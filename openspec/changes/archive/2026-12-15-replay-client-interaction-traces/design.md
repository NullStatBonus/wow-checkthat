## Context
CTProbe records result counts independently of non-nil values. Multiple reload readings preserve different counters.

## Goals
Compare full call shapes and saved session transitions on each build.

## Decisions
Use all saved counters for replay. Require an explicit callback to consume multiple samples. Reuse the item reference line provider for cached bare item links and retain the separate click toggle. Include the shared T1 Hide in T4 playback.

## Risks
Concurrent probe actions limit attribution of the last tooltip line count. Refresh alone has no measured clearing behavior.

## Non-Goals
Live pointer timing and further calibration remain under #494.
