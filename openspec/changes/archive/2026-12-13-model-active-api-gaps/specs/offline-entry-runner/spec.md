## ADDED Requirements

### Requirement: Active client state and formatting

At level 9 the runner SHALL resolve item locations, reward metadata, manual clocks and text formatting from the current simulation.

#### Scenario: Same ID replaces a held stack
- **WHEN** a fixture rebuilds the source inventory without an explicit cursor
- **THEN** the old pickup cannot remove the new stack

#### Scenario: Mutable quest records
- **WHEN** a caller edits a returned reward spell record
- **THEN** the next lookup retains the original fixture values

#### Scenario: Manual duration clock
- **WHEN** a duration uses a manual clock
- **THEN** game time alone does not advance that duration

#### Scenario: Local texture markup
- **WHEN** text mixes a known addon texture with numeric textures
- **THEN** loose-file stripping preserves the numeric textures
