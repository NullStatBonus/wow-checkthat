## ADDED Requirements

### Requirement: Scenario snapshots and legacy service fixtures
Level 9 SHALL return independent scenario icon and tiered spell lists and read configured battleground eligibility by list index on both clients.

#### Scenario: Report privacy
- **WHEN** an enabled and unthrottled Era feedback form submits a string
- **THEN** only the API name enters the transient request trace

#### Scenario: Scenario progress
- **WHEN** a configured scenario progresses to another step and then completes
- **THEN** the step callback marks the change and completion fires once with the configured rewards
