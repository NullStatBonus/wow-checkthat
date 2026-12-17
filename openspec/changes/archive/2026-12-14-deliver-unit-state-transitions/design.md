## Context
The event inventory in #545 exposed high-use callbacks with no fixture delivery.

## Goals
Exercise real state changes through existing providers and preserve behavior for older anonymous casts and vehicle flags.

## Decisions
Compare normalized old and new player values. Use known tokens for secondary resources. Require explicit vehicle details for entry. Treat an explicit cast ID as identity only while its spell remains active on the same unit in the same mode.

## Risks
Generated signatures and Blizzard consumers support the payloads. Exact timing and frequency need client comparisons.

## Non-Goals
Live order calibration remains under #545. No protected actions run in game.
