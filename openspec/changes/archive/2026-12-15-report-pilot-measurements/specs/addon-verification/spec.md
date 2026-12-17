## ADDED Requirements
### Requirement: Publish attributable pilot counts
The candidate summary SHALL report required and exercised scenarios, exact and derived answer counts, distinct measured APIs, stub and typed default counts and unresolved steps separately for each client without including API labels.
#### Scenario: No measured calls
- **WHEN** verified scenarios use no measured answers
- **THEN** the summary reports zero measured APIs and answers for that client
#### Scenario: Invalid input counters
- **WHEN** a measurement row has no calls, invalid counts or inconsistent attribution before aggregation
- **THEN** verification fails even if another source masks the invalid counts
