## ADDED Requirements

### Requirement: Load Forever panel bootstrap functions
Forever SHALL load only the tagged bootstrap files for auction house, trainer and generic trait entry points before panel load.

#### Scenario: Failed request
- **WHEN** the auction house loader reports failure
- **THEN** the bootstrap does not show the auction panel
