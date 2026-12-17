## ADDED Requirements

### Requirement: Serve Era panel calls from shared state
Era SHALL resolve legacy spellbook queries, visible faction and crafting rows and auction operations using their existing data providers.

#### Scenario: Auction cancellation
- **WHEN** the player cancels an eligible visible owner row
- **THEN** the simulation deducts the cancellation cost once and schedules an owner refresh

#### Scenario: Hidden selection
- **WHEN** a crafting header hides a selected recipe and expands again
- **THEN** the same recipe is selected
