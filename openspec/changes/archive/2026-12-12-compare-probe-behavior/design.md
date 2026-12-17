# Design
## Context
The existing behavior probe exercises a programmatic click, movement and text insertion. Saved readings have no independent build identity.
## Goals / Non-Goals
Keep the three observations across reload and compare like builds. Physical input, screen rendering and player observations belong to #496. Wider calibration remains in #494.
## Decisions
Capture the build with the reading, preserve older data without inferring its provenance and use the existing addon test runner to execute the same code. Read saved data only with the restricted parser. Never interpolate a reading into Lua or print arbitrary saved strings.
## Risks / Trade-offs
A failed probe call or stale build cannot prove agreement. Empty edit callbacks can be meaningful when both edit operations completed.
