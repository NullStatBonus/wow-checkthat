## ADDED Requirements

### Requirement: Level 9 text and frame interactions
The level 9 runner SHALL preserve observable widget and frame state across text selection, button transitions, character updates, mail processing and simulated loot distribution on supported clients.

#### Scenario: Selection crosses lines
- **WHEN** a selected byte range spans multiple visible lines
- **THEN** the font string returns local rectangles consistent with its modeled character positions

#### Scenario: Control state changes
- **WHEN** a disabled button becomes enabled and receives the same enabled state again
- **THEN** the enable handler runs once

#### Scenario: Mail is pending
- **WHEN** an offline mail command is pending
- **THEN** the open-all handler waits before another retrieval

#### Scenario: Manual loot follows cleanup
- **WHEN** an automatic loot table is cleared
- **THEN** the next manual selection does not inherit an automatic collection state

#### Scenario: Character data changes
- **WHEN** the addon refreshes supported character rows
- **THEN** labels and tooltips reflect the active fixture and available stat data
