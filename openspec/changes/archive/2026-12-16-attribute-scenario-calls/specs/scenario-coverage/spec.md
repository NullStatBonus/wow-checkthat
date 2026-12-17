## ADDED Requirements

### Requirement: Attribute simulator calls to scenarios

A required scenario with one matching test SHALL retain its own measurement and mock counts and observed simulator limitations. Client totals SHALL continue to include all tests.

#### Scenario: Two tests use different providers

- **WHEN** a test relies on a chosen default and another test in the same file supplies a mock
- **THEN** the scenario details distinguish these calls and preserve measurement counts across reloads
- **AND** passing assertions retain their verified status independently of simulator confidence
