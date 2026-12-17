# Design
## Context
One test class took 64.5 seconds of a 64.6 second Python stage. The UI source target removes the inputs it needs. Rego trusts numeric version flags parsed from arbitrary text.
## Goals / Non-Goals
Keep all tests and the same process limit. Source mismatches remain tracked in #502, #503 and #504. No changes to the player addon or release version.
## Decisions
Opt independent classes into scheduling by method. Retain whole classes by default. Forward source paths only under the established opt-in. Check actual semantic versions at release boundaries.
## Risks / Trade-offs
Shared class fixtures require whole-class scheduling. Timing data can be missing on a cold run. Keep serial execution available.
