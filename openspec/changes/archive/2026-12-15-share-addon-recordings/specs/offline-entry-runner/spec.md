## ADDED Requirements

### Requirement: Shared recordings for addon test workers

The addon test runner SHALL share the relevant bundled recording groups across workers for each requested client without changing build checks or test results.

#### Scenario: Multiple test files target both clients
- **WHEN** an addon has two test files that read a recorded item on Era and Forever
- **THEN** workers for each client share one temporary projection and return the same results as the full recording bundle
- **AND** seeded clean controls continue to read the full bundle
