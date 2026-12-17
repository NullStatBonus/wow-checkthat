## ADDED Requirements

### Requirement: Offline dialog, item and audio state

Level 9 SHALL use current fixtures for supported dialog, item, tooltip, sound and registered setting queries.

#### Scenario: Sound stopped by handle

- **WHEN** a caller stops one of two active handles
- **THEN** the matching handle stops playing and the other remains active

#### Scenario: Inspect an item

- **WHEN** a supported tooltip setter reads an occupied inventory slot
- **THEN** the displayed item matches the current occupant

#### Scenario: Register a setting

- **WHEN** an addon writes a registered setting
- **THEN** the registered default remains separate from the current value

#### Scenario: Hide a skill group

- **WHEN** the caller collapses a header before the selected skill
- **THEN** visible indices change while selection follows the same skill
