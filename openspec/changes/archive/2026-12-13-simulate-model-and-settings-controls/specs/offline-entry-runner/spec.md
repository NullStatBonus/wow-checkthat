## ADDED Requirements

### Requirement: Level 9 model and edit controls

The level 9 runner SHALL apply frame input, scene transitions, preview icon choices and settings changes to the affected objects on both client tracks.

#### Scenario: Multiple callbacks read a movement

- **WHEN** the pointer moves before a frame
- **THEN** each reader sees the displacement and the next stationary frame sees zero

#### Scenario: A scene changes camera

- **WHEN** an orbit camera transitions with modifications retained
- **THEN** transfer the target, orientation and zoom changes relative to the previous scene without changing a separate camera

#### Scenario: A preview uses spell icons

- **WHEN** a spellbook-only icon provider has entries
- **THEN** preview casts and aura samples use available icons

#### Scenario: A setting changes

- **WHEN** a registered proxy or addon setting commits a value
- **THEN** use its backing store and registered change callbacks

#### Scenario: An edit system moves

- **WHEN** a selected system moves or snaps to another system
- **THEN** update its anchor and dirty state using the effective scale

#### Scenario: A direct loader lacks its dependency

- **WHEN** the parent initialization succeeds but a direct loader calls a known absent method
- **THEN** keep that direct call outside modeled coverage and identify the missing method
