## ADDED Requirements

### Requirement: Unit and settings state
At level 9 both clients SHALL resolve unit display flags, helm and cloak preferences and chat device queries from current scenario state.

#### Scenario: Replace or remove units
- **WHEN** a roster member, target, pet or nameplate disappears or is replaced
- **THEN** its former display flags no longer apply
- **AND** vehicle display flags require a vehicle

#### Scenario: Change equipment preferences
- **WHEN** a test hides the helm
- **THEN** the cloak preference remains unchanged
- **AND** character reset restores both defaults

#### Scenario: Enumerate chat devices
- **WHEN** a fixture supplies input and output drivers
- **THEN** each chat list reports its own count and zero-based names
- **AND** out-of-range lookups return nil
