## MODIFIED Requirements

### Requirement: Partial widget transitions
W23 replay SHALL compare the before value, error outcome and after value of the cursor setter. Replay SHALL retain the separate check for the initial text of a bare font string.

#### Scenario: Captured cursor results
- **WHEN** a full EditBox sequence sets text and later sets the cursor position
- **THEN** the probe records intermediate cursor positions after each intervening setter and replay checks each available observation

#### Scenario: Older observation
- **WHEN** a historical scan lacks intermediate positions
- **THEN** replay checks both recorded endpoints without counting missing intermediate positions as observations

#### Scenario: Quick cursor sequence
- **WHEN** a fresh edit box receives the text probe, a five-letter limit and numeric mode
- **THEN** the cursor moves from five to zero when numeric mode is enabled

## ADDED Requirements

### Requirement: Attribute fresh HTML height assumptions
Level 9 SHALL report the initial SimpleHTML height fallback as a chosen default for addon calls.

#### Scenario: Populated HTML control
- **WHEN** test setup reads an initial height and the addon reads a measured paragraph
- **THEN** the setup call does not lower addon confidence
