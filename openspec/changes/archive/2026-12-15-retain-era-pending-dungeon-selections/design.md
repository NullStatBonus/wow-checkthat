## Context
Shared LFGFrame issues separate selection and join calls. Both finders are disabled on Era.

## Goals
Catch incorrect category and ID selection without activating a queue.

## Decisions
Validate supplied lists before replacement. Keep the existing shared insertion order and duplicate suppression.

## Risks
Era native selection behavior is unmeasured. Missing maps keep the existing fallback.

## Non-Goals
Queue activation and live confirmation remain outside this simulation under #547.
