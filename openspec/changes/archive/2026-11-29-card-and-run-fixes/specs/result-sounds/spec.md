## MODIFIED Requirements

### Requirement: One sound for the passes at run start
Steps that pass when the run starts SHALL play one `chime-up` together, named for the first of them. When those passes leave the run with no open step, the one sound SHALL be `finish`.

#### Scenario: Passes at run start
- **WHEN** three async steps pass as the run starts
- **THEN** `chime-up` plays once

#### Scenario: Passes at run start finish the run
- **WHEN** every step of a run is async and passes as the run starts
- **THEN** `finish` plays once and `chime-up` does not, and the log has `sound finish for <first step id>`
