## ADDED Requirements

### Requirement: Callback inheritance across source load phases
The inheritance generator SHALL resolve loader-created callback wrappers to their original function identities before checking inheritance.

#### Scenario: A late row inherits a registry callback
- **WHEN** a row inherits a wrapped registry method and both the original source and installed provider match
- **THEN** the packaged row can use the parent method with independent callback state

#### Scenario: A row supplies its own loader
- **WHEN** the row implements its own OnLoad
- **THEN** the generated registry methods leave that implementation intact
