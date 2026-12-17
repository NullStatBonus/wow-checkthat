## ADDED Requirements

### Requirement: Focused item scan progress
The probe SHALL report checked and total items every fifteen seconds while actively scanning, on combat pause and resume, on manual pause and when the player requests status. Pending answers SHALL be excluded from the checked count.

#### Scenario: Item still pending
- **WHEN** seven of eight attempted items have returned and the player asks for status
- **THEN** the probe reports seven checked and the waiting item without issuing another read
