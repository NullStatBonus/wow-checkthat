## ADDED Requirements

### Requirement: Verify saved attempt order

Strict drift, addon verification and failed fact replay SHALL require a verdict for every attempt used as settled evidence and check each supplied attempt number against its one-based position.

#### Scenario: Reordered attempts

- **WHEN** a saved step lists attempt 2 before attempt 1
- **THEN** the step cannot supply a verified result, a complete run writer or a failed fact fixture

#### Scenario: Valid retry

- **WHEN** a completed retry passes after an earlier failure with no recorded number
- **THEN** the missing number alone does not invalidate the final pass
