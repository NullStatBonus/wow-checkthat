## Context
Unit tests of a provider do not establish that the probe addon received an event.

## Goals
Record actual callback names and payloads for existing service paths.

## Decisions
Keep the Era multi-stack auction and Forever raid browser separate. Use the current stats and quest snapshots to avoid unrelated resets. Cancel exit requests before the normal reload.

## Risks
An incoming state change can be mistaken for an addon action. Test the inbound classification for the quest choice and speed update.

## Non-Goals
Live calibration stays with #494. Remaining catalog triage stays with #877.
