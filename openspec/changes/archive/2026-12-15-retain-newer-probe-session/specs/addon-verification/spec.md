## ADDED Requirements

### Requirement: Separate retained behavior from newer probe sessions
Verification SHALL preserve the widget build and use a newer same-interface timer session for player guidance without awarding live credit.

#### Scenario: Completed run after a patch
- **WHEN** the saved session is newer than the widget trace and a matching finished run exists on the newer build
- **THEN** the report identifies both builds and the guide avoids repeating completed checks while calibration is pending

#### Scenario: Legacy report
- **WHEN** the report lacks the optional session build
- **THEN** the guide continues to use its original probe build
