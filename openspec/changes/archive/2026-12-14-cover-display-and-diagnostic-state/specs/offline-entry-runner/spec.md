## ADDED Requirements

### Requirement: Local display and diagnostic state
Level 9 SHALL expose the cinematic override independently of playback and retain frame text only in an explicitly enabled bounded buffer.

#### Scenario: Dialog closes
- **WHEN** the override is disabled while a cinematic plays
- **THEN** playback remains active and the override state is false

#### Scenario: Diagnostic capture spans frames
- **WHEN** an opted-in test appends strings on separate frames within the byte limit
- **THEN** the fixture retains their concatenation until cleared

### Requirement: Explicit display predicates and queue requests
Level 9 SHALL use supplied resistance results and distinguish Forever display predicates and queue requests from service outcomes.

#### Scenario: Rated queue request
- **WHEN** an eligible fixture requests a supported rated queue
- **THEN** the selected kind is recorded without entering a match
