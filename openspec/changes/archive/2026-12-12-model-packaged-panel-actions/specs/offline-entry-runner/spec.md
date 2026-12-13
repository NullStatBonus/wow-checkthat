## ADDED Requirements

### Requirement: Level 9 panel actions follow active frame state

The runner SHALL model client-specific panel state and respect opening restrictions for supported panel actions.

#### Scenario: Shared registered panel attributes

- **WHEN** a registered panel first receives a layout attribute override
- **THEN** it inherits the remaining layout attributes without notifying attribute handlers or changing the registered defaults
- **AND** showing and hiding the panel updates its active slot

#### Scenario: Bag query after toggling an equipped bag

- **WHEN** a permitted toggle opens an equipped bag
- **THEN** the open query returns its frame index on Era and true on Forever

#### Scenario: Repeated character tab request

- **WHEN** the selected character tab is requested again with onlyShow enabled
- **THEN** the character panel remains open

#### Scenario: Visible gossip rows

- **WHEN** the player-facing option helper receives the one-based index of a row on a shown gossip frame
- **THEN** the runner selects the option by that row's order index
- **AND** a hidden frame or absent row leaves the selection unchanged

#### Scenario: Objective details after quest selection

- **WHEN** Era queries objectives without specifying a row after selecting a quest
- **THEN** the runner returns the selected quest's objectives

#### Scenario: Disabled map on Forever

- **WHEN** the game rule disables the world map and the quest log is toggled
- **THEN** the map remains closed
