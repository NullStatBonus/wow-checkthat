## ADDED Requirements

### Requirement: Scope suggested raid selection to raid finder availability
The inventory SHALL defer GetBestRFChoice only with one false boolean raid finder gate for the matching client build. The raw entry and implementation class SHALL remain in the census.

#### Scenario: Disabled raid finder
- **WHEN** the matching capture reports the raid finder disabled
- **THEN** the suggested raid and raid choice order are deferred
- **AND** shared role, lock, queue and flexible raid queries remain active

#### Scenario: Ambiguous gate
- **WHEN** gate observations disagree or contain multiple values
- **THEN** the suggested raid remains active
