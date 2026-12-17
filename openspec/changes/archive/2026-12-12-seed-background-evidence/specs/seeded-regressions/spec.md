## ADDED Requirements

### Requirement: Detect missing and stale background reports
The seeded suite SHALL pair working and defective addon callbacks on both clients. Each control SHALL require the expected event sequence and evidence before a defect can earn detection credit.

#### Scenario: Hidden view
- **WHEN** an injected bag update schedules a delayed report while the view is hidden
- **THEN** the control records nothing early and reports once the timer fires
- **AND** suppressing the callback for a hidden view fails the expected check

#### Scenario: Replaced run
- **WHEN** a run is replaced with the same ID before an earlier timer fires
- **THEN** the old callback records nothing and a new bag update reports successfully
- **AND** a guard that checks only the ID fails the stale report check

#### Scenario: Resumed run
- **WHEN** an addon loads before a run starts and loads again after a simulated reload
- **THEN** the control reports the restored value only in the resumed run
- **AND** omitting the restored fact fails its named assertion
