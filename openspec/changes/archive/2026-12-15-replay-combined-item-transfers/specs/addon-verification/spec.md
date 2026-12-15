## ADDED Requirements

### Requirement: Preserve grouped item transfers
The probe SHALL end a same-slot hold at unlock. Calibration SHALL accept two complete recorded moves in one burst when both drop records match it and a same-slot return precedes a transfer.

#### Scenario: Cursor clears after unlock
- **WHEN** the first burst includes the complete return and subsequent transfer
- **THEN** the verifier replays both event sequences without requiring another burst
