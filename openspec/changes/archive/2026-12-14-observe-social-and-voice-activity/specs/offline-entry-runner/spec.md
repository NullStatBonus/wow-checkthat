## ADDED Requirements

### Requirement: Social and profiling fixture queries
Level 9 SHALL resolve rank permissions and CPU samples from fixture state and deliver Era honor requests only for a current inspection.

#### Scenario: Cancel an inspection
- **WHEN** an Era inspection is cleared before its honor callback runs
- **THEN** the pending result is discarded

#### Scenario: Reset sampled CPU totals
- **WHEN** a test resets CPU usage
- **THEN** event and frame samples both return zero time and calls
