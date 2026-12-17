## MODIFIED Requirements

### Requirement: Show completed background checks
An open tracker SHALL refresh when background checks settle without a foreground result.
#### Scenario: Hidden card
- **WHEN** a background check passes behind a hidden manual card
- **THEN** the expanded step and category counts update while the card remains hidden and focus stays unchanged
#### Scenario: Visible card
- **WHEN** a background check completes while a manual card is visible
- **THEN** progress updates without dropping the note or changing the selected step
#### Scenario: Background checks waiting for the observation window
- **WHEN** a selected background check still needs the end of the run to judge absence or a maximum
- **THEN** the handoff describes how to finish the observation without requiring another action after all results exist
