## ADDED Requirements

### Requirement: Consume explicit gamepad allowances
Level 9 SHALL consume each supplied mouse allowance once for valid addon calls, record denied attempts for clean checks and leave actual input untouched.

#### Scenario: A click needs both allowances
- **WHEN** the addon attempts a click with down allowed and up denied
- **THEN** the clean check reports the blocked click and the down allowance remains available

#### Scenario: The test supplies no allowance
- **WHEN** an addon requests a wheel action without a wheel allowance in the map
- **THEN** the call remains unresolved
