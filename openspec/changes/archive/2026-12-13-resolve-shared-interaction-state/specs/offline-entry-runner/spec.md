## ADDED Requirements

### Requirement: Shared interaction state on both clients

The level 9 client SHALL connect equipment confirmations, threat, social queries, flight map display and faction reads to fixture state.

#### Scenario: Confirm a named bag equip

- **WHEN** a pending bind-on-equip item has been replaced before acceptance
- **THEN** acceptance leaves the replacement untouched

#### Scenario: Distinguish threat targets

- **WHEN** different unit tokens resolve to the same mob GUID
- **THEN** each reads the same configured lead status

#### Scenario: Deliver a friends-of-friends response

- **WHEN** a configured account request reaches its timer callback
- **THEN** the client supplies the filtered list and emits the success event without a payload

#### Scenario: Display a flight map

- **WHEN** the active taxi map has a configured texture
- **THEN** the supplied texture region receives that file ID
- **AND** closing the map preserves benchmark mode

#### Scenario: Read player race faction

- **WHEN** the requested race matches the player's configured race and faction
- **THEN** the result contains the faction name and group tag
