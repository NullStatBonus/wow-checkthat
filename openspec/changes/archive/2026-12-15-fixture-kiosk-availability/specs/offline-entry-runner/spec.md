## ADDED Requirements

### Requirement: Synthetic kiosk availability
Level 9 SHALL use an explicit boolean in an enabled kiosk session to select synthetic login availability on both clients. Configured reads SHALL count as chosen answers.

#### Scenario: Enabled login fixture
- **WHEN** loginAvailable is true and Kiosk.GetKioskLoginInfo is called without arguments
- **THEN** the fixture returns three fixed dummy strings without reading account details

#### Scenario: Negative or absent evidence
- **WHEN** loginAvailable is false
- **THEN** the configured call returns no values
- **AND** removing the flag restores missing-call diagnostics
