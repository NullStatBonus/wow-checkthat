## ADDED Requirements

### Requirement: Reject conflicting assertion labels

A required label SHALL receive no credit if any assertion with that label fails during the same test, including a caught assertion failure.

#### Scenario: Repeated label with a caught failure

- **WHEN** a test passes and fails the same required label in either order and catches the error
- **THEN** the test can pass but the scenario remains unverified and lists that label under missing checks
- **AND** independent labels with only successful checks retain credit
