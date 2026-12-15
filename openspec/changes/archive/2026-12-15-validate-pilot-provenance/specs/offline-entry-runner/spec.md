## ADDED Requirements

### Requirement: Candidate writer and counter validation
The public pilot gate SHALL require identified complete-run writers and integer verification counts.

#### Scenario: Unknown writer among known versions
- **WHEN** either client's completed runs include an unknown writer
- **THEN** refuse the public claim and preserve private diagnostics

#### Scenario: Non-integer count
- **WHEN** a boolean or floating-point value equals an expected scenario, failure or seed count
- **THEN** refuse the public claim
