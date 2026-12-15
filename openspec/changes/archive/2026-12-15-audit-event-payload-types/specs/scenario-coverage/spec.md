## ADDED Requirements

### Requirement: Audit simulator callback argument types
The delivery report SHALL compare supplied primitive argument types with the selected client's documented fields without recording argument values or changing delivery totals.

#### Scenario: A callback has correct arity and a wrong primitive
- **WHEN** the probe receives a number where a string is required
- **THEN** the report identifies the event, trigger, one-based position, expected type and received type
- **AND** the arity report stays unchanged

#### Scenario: A field is opaque or lacks type metadata
- **WHEN** a callback supplies an opaque type or a manifest or trace lacks field types
- **THEN** the report lists that event as unchecked for types and retains the available arity checks

#### Scenario: A nullable primitive is omitted or nil
- **WHEN** the callback omits an optional trailing primitive or passes nil at its position
- **THEN** the report records no type mismatch for that field
