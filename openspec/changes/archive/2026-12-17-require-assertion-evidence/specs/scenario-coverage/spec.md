## ADDED Requirements

### Requirement: Verify callable and structural assertion evidence
Required scenario labels SHALL receive credit only for callable error checks and structurally present fields in table comparisons. Reusing a rejected label SHALL NOT restore credit in the same test.

#### Scenario: Missing callback
- **WHEN** a required raises check receives a non-callable value and the attempted call throws
- **THEN** ordinary test execution retains the error result and the scenario lists the missing check

#### Scenario: Hidden callable
- **WHEN** a real call metamethod raises the expected error behind a protected metatable
- **THEN** the label remains eligible for credit

#### Scenario: Lazy setting
- **WHEN** a structural comparison succeeds only because a missing key on either side is supplied by a metatable
- **THEN** the required label remains unverified even if the lookup populated the missing key
- **AND** an independent explicit comparison of the effective value can verify its own label
