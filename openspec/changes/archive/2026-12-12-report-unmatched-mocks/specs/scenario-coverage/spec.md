## ADDED Requirements

### Requirement: Attribute mock answers to addon calls
Confidence SHALL report per-client counts of matched and unmatched addon mock calls by API under `mockAnswers`, without argument or result values. Unmatched calls SHALL prevent HIGH confidence in tests and verified offline blocks without changing mock behavior or strict stub rules.

#### Scenario: Unexpected arguments
- **WHEN** an addon invokes a configured mock outside every rule on one client
- **THEN** the call returns nothing and only that client records a miss and loses HIGH eligibility

#### Scenario: Intentional empty result
- **WHEN** a matching rule returns no values
- **THEN** the call counts as matched even after a dynamic replacement and reload

#### Scenario: Independent counters
- **WHEN** test code invokes a mock directly
- **THEN** the existing total call counter includes that call and the addon confidence counts exclude it
