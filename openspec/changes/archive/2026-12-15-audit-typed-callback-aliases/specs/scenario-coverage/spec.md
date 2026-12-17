## ADDED Requirements

### Requirement: Audit callback aliases against build evidence
The simulator callback report SHALL use matching build declarations for structure and numeric enumeration checks and keep secrets unchecked.

#### Scenario: Enumeration needs numeric evidence
- **WHEN** the client's integer enumeration values and payload declaration agree on the build
- **THEN** a string instead of a numeric bag index is a type mismatch
- **AND** absent or mismatched evidence leaves that alias unchecked

#### Scenario: Absent required GUID
- **WHEN** the callback reports nil at a required WOWGUID position
- **THEN** the report lists the event, trigger and position for review without claiming live agreement

#### Scenario: Secret argument
- **WHEN** the probe receives a secret proxy
- **THEN** it records only the secret marker and leaves the underlying type unchecked
