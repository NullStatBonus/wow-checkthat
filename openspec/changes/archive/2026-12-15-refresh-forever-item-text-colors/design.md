## Context
Forever ColorManager documents override-aware quality tokens. The stock scrolling frame decides which font strings to refresh.

## Goals
Let authors detect stale colors without altering the source text, base color or layout.

## Decisions
Share the quality lookup with the existing override API. Cache RGB values per font string and return copies through ctx.itemTextColors.

## Risks
The refresh model infers cache timing from stock callers.

## Non-Goals
Era rendering, other named colors and final pixels remain unverified under #547 and #496.
