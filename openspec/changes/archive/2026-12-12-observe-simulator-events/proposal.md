## Why

The event inventory reports static lifecycle coverage. It cannot show whether simulated state changes reach an addon (#545).

## What Changes

Collect event callbacks from a listening addon on both clients and publish the observed names, triggers and gaps.

## Capabilities

### Modified Capabilities

- `scenario-coverage` – distinguish event delivery in the simulator from static support.

## Impact

Repository coverage tool, fixture and tests only. API release thresholds stay unchanged.
