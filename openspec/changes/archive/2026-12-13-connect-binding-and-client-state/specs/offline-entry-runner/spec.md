## ADDED Requirements

### Requirement: Binding and client state transitions

At level 9 the runner SHALL expose movement, current input device, occupied vehicle seats and raid profile edits through their existing state providers.

#### Scenario: Overlapping controls

- **WHEN** one moving direction stops while another remains held
- **THEN** movement stays active and the stop event waits for the final release

#### Scenario: Vehicle seat change

- **WHEN** a permitted seat change skips an occupied seat
- **THEN** the prior occupant stays in place and the new controls apply before the passenger event

#### Scenario: Raid profile rollback

- **WHEN** a saved profile copy is restored
- **THEN** its options and position revert without changing other profiles

### Requirement: Bulk gap evidence

The UI source report SHALL preserve unresolved entries and distinguish loaded Lua callers, binding scripts and source definition candidates without changing coverage credit.

#### Scenario: Script outside the loaded file set

- **WHEN** a binding calls an unresolved name defined only in an unloaded file
- **THEN** the report retains both the binding and the candidate definition and the entry remains unresolved
