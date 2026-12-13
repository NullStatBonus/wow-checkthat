## ADDED Requirements

### Requirement: Level 9 panel selection and refresh
The offline runner SHALL apply client-specific selection, visibility and row state to level 9 panels in both simulator modes.

#### Scenario: Icon filter or bank tab changes
- **WHEN** a popup changes its filter or a Forever bank tab changes selection
- **THEN** the selector uses current provider data and refreshes the selection

#### Scenario: Era spell lookup
- **WHEN** a spell button is outside the active pet or skill page bounds
- **THEN** slot lookup returns three nil results

#### Scenario: Help reopens
- **WHEN** an addon toggles the hidden help panel outside kiosk mode
- **THEN** the panel opens and can reflect ticket status updates

#### Scenario: Statistics tree collapses
- **WHEN** a Forever statistics category collapses
- **THEN** the scroll layout excludes hidden children

#### Scenario: Friendship faction changes
- **WHEN** the requested faction differs from the current gossip faction
- **THEN** reputation data excludes the unrelated friendship
