## ADDED Requirements

### Requirement: Deliver player and cast state changes
Level 9 SHALL deliver player power, absorb, predicted healing and death transitions, explicit vehicle entry, vehicle exit and active cast updates.

#### Scenario: A spell continues
- **WHEN** a patch changes the timing of an active spell with the same explicit cast identity
- **THEN** the client delivers a delay or channel update with the supplied identity and preserves the start time unless overridden

#### Scenario: Anonymous casts
- **WHEN** a test repeats a cast without a supplied identity
- **THEN** the next cast still starts independently

#### Scenario: Vehicle details
- **WHEN** an unmounted player enters a vehicle with complete entry details
- **THEN** the event supplies the player, frame visibility, control seat, indicator ID, vehicle GUID, exit permission and pitch flag

#### Scenario: Stable player state
- **WHEN** a player patch leaves absorbs, predicted heals, death and resource values unchanged
- **THEN** those transitions do not repeat
