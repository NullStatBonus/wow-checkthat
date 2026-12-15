## Context
The existing unit captures include buffed attributes, sparse return tuples and a failed secret read.

## Goals
Preserve exact arity and separate supplied character data from estimates.

## Decisions
Run the original probe readers against each valid snapshot. Require a successful Forever health capture even when the older error is present.

## Risks
Public maxima cannot reveal hidden health or power. The replay checks their secret markers.

## Non-Goals
General character stat prediction and live raid outcomes remain outside these samples (#494).
