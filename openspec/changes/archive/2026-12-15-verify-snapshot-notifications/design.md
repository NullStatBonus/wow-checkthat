## Context
The Era event schemas specify zero arguments.
## Goals
Verify listeners without introducing request APIs or simulating access.
## Decisions
Accept only true under either named Era field. Use registered listeners and retain inbound-only accounting.
## Risks
Registration and schema evidence do not establish live activation.
## Non-Goals
Live service calibration remains in #494.
