## ADDED Requirements

### Requirement: Offer reproducible recording commands
Drift capture SHALL use the recording suggestion filter and preserve literal text. It SHALL keep missing globals separate from commands.

#### Scenario: Omitted arguments
- **WHEN** a test reports an empty call without a recoverable argument list
- **THEN** no command is produced for that call

#### Scenario: A later eligible observation
- **WHEN** an ineligible call precedes a recordable call to the same API
- **THEN** the first eligible call appears once with its recorded arguments
