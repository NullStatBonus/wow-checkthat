## ADDED Requirements

### Requirement: Level 9 inventory and money transitions

The level 9 client SHALL keep fully resolved equipment swaps, money displays and offer state consistent with simulated character data.

#### Scenario: A bag item displaces worn gear

- **WHEN** a complete valid equipment set moves a bag item into an occupied slot
- **THEN** the requested item is worn and the displaced item remains available in its new location

#### Scenario: An equipment move is locked

- **WHEN** a locked move would invalidate a fully resolved swap
- **THEN** the client rejects the swap without moving other items

#### Scenario: Trade money changes

- **WHEN** the target offer changes and a visible target money frame receives the corresponding event
- **THEN** the displayed amount reflects the new offer

#### Scenario: Colorblind mode changes

- **WHEN** the next money amount uses texture formatting with colorblind mode enabled
- **THEN** the value uses denomination symbols instead of coin images

#### Scenario: An offer or bank slot changes

- **WHEN** an addon refreshes a supported trade or bank item button
- **THEN** that button reflects the current simulated slot
