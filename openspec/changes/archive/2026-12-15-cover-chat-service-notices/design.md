## Context
Both builds document chat notices with the usual chat payload. A denied channel leave on Forever has one argument.

## Goals
Preserve sender, line lookup and channel state. Attribute each callback to its actual trigger.

## Decisions
Reuse incomingChat and the existing line store. Check the ping setting and guild membership. Return before mutating joined channels on a refused leave. Use the existing exact-build feature gates for mode events.

## Risks
Source declarations do not establish live timing. Keep the notices inbound only and distinguish them from direct API responses.

## Non-Goals
Live response calibration remains in #494. Additional catalog triage remains in #877.
