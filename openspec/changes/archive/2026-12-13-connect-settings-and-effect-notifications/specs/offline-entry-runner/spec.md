## ADDED Requirements

### Requirement: Settings notifications and scripted effect snapshots

The level 9 client SHALL notify settings listeners synchronously and provide independent scripted effect snapshots to the stock UI.

#### Scenario: Notify settings listeners

- **WHEN** registration completes or a panel is requested
- **THEN** listeners run before the call returns with zero arguments for completion or two nullable arguments for the panel

#### Scenario: Resolve animation callbacks

- **WHEN** Blizzard Lua replaces numeric trajectory IDs with callbacks
- **THEN** subsequent reads retain the configured numeric IDs

#### Scenario: Change the effect list

- **WHEN** a fixture replaces or clears the effect list
- **THEN** only Forever emits SCRIPTED_ANIMATIONS_UPDATE
