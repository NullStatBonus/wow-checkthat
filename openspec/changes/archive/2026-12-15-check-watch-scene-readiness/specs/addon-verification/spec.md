## ADDED Requirements

### Requirement: Required watch scene variants
Readiness SHALL require the matching client variants for bank, breath and vendor readings on one profile per group. Chat, target and conversation variants MAY span profiles on the same build. Import SHALL preserve independent variants within a build and profile.

#### Scenario: Separate timer events
- **WHEN** a profile records a breath timer and a later file records a fatigue timer on the same build
- **THEN** both variants remain and only the breath variant satisfies the breath check

#### Scenario: Bank interaction only
- **WHEN** the only bank event is a banker interaction
- **THEN** the bank reading stays incomplete until a bank opening is recorded
