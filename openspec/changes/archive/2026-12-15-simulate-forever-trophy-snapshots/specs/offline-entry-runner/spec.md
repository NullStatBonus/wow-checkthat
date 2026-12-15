## ADDED Requirements

### Requirement: Simulate Forever trophy snapshots independently of panel availability
Level 9 SHALL distinguish catalog indices from trophy IDs and preserve the saved selection unless an unlocked save has an explicit successful result.

#### Scenario: Preview a locked trophy
- **WHEN** an addon previews a locked ID and reverts the appearance
- **THEN** the preview returns to the saved ID and the saved selection stays unchanged

#### Scenario: Supply a successful replacement
- **WHEN** an addon saves an unlocked ID with a true result
- **THEN** replacement listeners see the new saved ID without loading the excluded panel
