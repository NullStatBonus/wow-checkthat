## ADDED Requirements

### Requirement: Fixture-driven instance, loot and quest state

The level 9 client SHALL use shared fixture state for supported quest, instance and loot calls and preserve loaded confirmation handlers.

#### Scenario: Reset eligible instances

- **WHEN** an eligible leader confirms a reset
- **THEN** only explicitly resettable ordinary dungeon saves are removed
- **AND** the low-level raid preference remains independent

#### Scenario: Query loot

- **WHEN** a unit has loot that the player cannot take
- **THEN** the two eligibility results distinguish presence from access

#### Scenario: Inspect a Forever encounter

- **WHEN** the caller reads encounter drops
- **THEN** passed drops follow other drops and caller mutations leave the fixture intact

#### Scenario: Refresh Forever quests

- **WHEN** the caller refreshes icons or uses an available quest item with a configured duration
- **THEN** the corresponding map cache is invalidated or the shared item cooldown starts
