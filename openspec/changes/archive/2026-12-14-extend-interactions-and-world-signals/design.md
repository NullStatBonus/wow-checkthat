## Context
The two pinned clients expose different legacy functions and event payloads.
## Goals
Reuse Blizzard functions and make fixture transitions observable.
## Decisions
Match panel ownership before closing. Ignore stale translation timers. Accept explicit item notices without inferring server results.
## Risks
Fixture timing and server eligibility remain unverified.
## Non-Goals
Remaining events, APIs and source dependencies stay under #545, #547 and #753.
