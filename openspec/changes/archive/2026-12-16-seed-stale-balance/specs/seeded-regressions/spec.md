## ADDED Requirements

### Requirement: Catch stale values in delayed background reports

The seeded controls SHALL check the reported balance after settlement on each client while the reporting frame is hidden.

#### Scenario: Balance changes between scheduling and delivery
- **WHEN** an injected bag update queues a report before a simulated purchase settles and the timer fires after settlement
- **THEN** the clean case emits one report at the settled balance and the defect fails the named balance assertion with the prior value
