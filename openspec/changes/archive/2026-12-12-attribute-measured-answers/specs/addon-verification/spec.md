## ADDED Requirements

### Requirement: Attribute measured answers
Verification SHALL check the build of each measured answer used by addon code against its client census.

#### Scenario: Partial import
- **WHEN** a newer import omits a template or loses to a richer existing answer
- **THEN** the surviving answer retains its own build

#### Scenario: Legacy answer
- **WHEN** the selected row has no build
- **THEN** the answer stays usable offline and cannot certify a live result

#### Scenario: Mixed builds
- **WHEN** a measured call uses a source from a different build
- **THEN** the report counts it as stale and full verification fails even if the table build matches
