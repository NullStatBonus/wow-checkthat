## ADDED Requirements

### Requirement: Simulated camera and input state

Level 9 SHALL update camera movement using elapsed simulated time, preserve saved views during a run, and distinguish automatic gamepad cursor requests from explicit changes.

#### Scenario: Mid-motion speed change

- **WHEN** an addon changes camera zoom speed during movement
- **THEN** only subsequent elapsed time uses the new speed

### Requirement: Item, cursor and macro queries

Level 9 SHALL derive paper doll flags, equipment candidates, cursor type and macro bodies from current fixture state.

#### Scenario: Switching cursor types

- **WHEN** a money pickup replaces a cleared macro cursor
- **THEN** the money query succeeds and the macro query returns false

#### Scenario: Equipment flyout

- **WHEN** a bag contains a compatible ring
- **THEN** its packed location maps to the item link for either ring slot
