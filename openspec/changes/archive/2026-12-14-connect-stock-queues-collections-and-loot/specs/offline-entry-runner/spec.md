## ADDED Requirements

### Requirement: Stock queue and collection helpers
The level 9 loader SHALL resolve stock queue pools, checkbox labels, Era tooltip and time helpers and Forever collection and weekly reward bootstraps when their source is present.

#### Scenario: Switch collection pages
- **WHEN** the Forever collection addon loads successfully and a toy shortcut selects an item
- **THEN** the supplied toy journal receives the item ID and the collections panel selects the toy tab

### Requirement: Connection and loot queries
The character provider SHALL keep home and world protocols independent of IP versions and expose fixture-backed loot specialization, bank reagent, GUID confirmation and world loot queries on supported clients.

#### Scenario: World loot identity
- **WHEN** a target provides world loot information and a GUID
- **THEN** unit and GUID lookups return equivalent details without exposing the fixture to mutation
