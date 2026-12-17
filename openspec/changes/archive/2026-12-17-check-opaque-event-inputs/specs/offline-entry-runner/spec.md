## ADDED Requirements

### Requirement: Event input evidence limits
Level 9 SHALL limit confidence when an addon receives an injected field with unknown type or a missing required GUID. Optional nils SHALL remain valid.

#### Scenario: Missing initiator
- **WHEN** a listener accepts an injected countdown cancellation with a nil required initiator
- **THEN** the event remains delivered and its payload appears in chosenDefaults

#### Scenario: Spell range identifiers
- **WHEN** a spell range update carries a name or numeric ID
- **THEN** the audit and injection check accept either type and flag a boolean identifier

#### Scenario: Nameplate unit tokens
- **WHEN** a nameplate unit event supplies an enum number instead of a unit string
- **THEN** the audit and injection check flag the unit field
