## ADDED Requirements
### Requirement: Replay client-specific character and runtime observations
The verifier SHALL require S2, S3, U12, M5, P9 and W22 on both clients, S5 on Era and I14, I17, S4, S6 and S13 on Forever. The replay SHALL preserve explicit fixture precedence and limit comparisons to observed fields.

#### Scenario: Partial encounter timeline
- **WHEN** a Forever bundle contains only one Edit Mode state
- **THEN** verification withholds calibration credit

#### Scenario: Recorded trait catalog
- **WHEN** a matching build supplies ordered tree nodes and a test sets an empty node list
- **THEN** the explicit empty list wins

#### Scenario: Incomplete language capture
- **WHEN** the only Era M5 reading is the early integer overflow
- **THEN** verification reports missing evidence
