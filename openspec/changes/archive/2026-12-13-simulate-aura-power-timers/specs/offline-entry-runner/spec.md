## ADDED Requirements

### Requirement: Timed aura power bars

Level 9 SHALL expose active power bar timers in aura order for units with explicitly tagged timed auras.

#### Scenario: A timer expires

- **WHEN** a tagged aura reaches its deadline
- **THEN** the runner removes the expired rows before notifying the unit
- **AND** the remaining indices, timer count and texture queries agree
- **AND** a query past the last row returns no values

#### Scenario: A timed aura is replaced

- **WHEN** a replacement uses the same ID and a later deadline
- **THEN** the previous deadline cannot remove the new aura or emit a timer update

#### Scenario: An ordinary aura lacks a bar

- **WHEN** the aura has no powerBarID
- **THEN** it contributes no power timer and retains its existing behavior
