## ADDED Requirements

### Requirement: Level 9 map and feedback helpers

The runner SHALL model map hierarchy, provider and pin state, task visibility, player and mode queries, help acknowledgements, spell alerts and frame callbacks.

#### Scenario: A task starts in another zone

- **WHEN** a known calling belongs to another map and the current map is a zone
- **THEN** Forever can show the calling and Era requires a matching map

#### Scenario: An action changes its alert type

- **WHEN** the action switches from a default alert to assisted rotation
- **THEN** the previous overlay hides and the new overlay belongs to the rotation frame

#### Scenario: A scroll row is released

- **WHEN** a subscribed row is released before its size changes
- **THEN** that size change does not queue another list layout

#### Scenario: Tooltip data changes

- **WHEN** a Forever tooltip switches from a spell to a unit and is cleared
- **THEN** the primary data identifies only the current content and clears with the tooltip
