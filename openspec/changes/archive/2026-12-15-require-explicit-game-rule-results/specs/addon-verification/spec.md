## ADDED Requirements

### Requirement: Explicit game rule observations
Current M4 verification SHALL require a boolean for each active flag and a single return in each matching same-build value template. Legacy false/error markers SHALL remain historical diagnostics only.

#### Scenario: Marker presented as a current answer
- **WHEN** an active flag contains an error marker instead of a boolean
- **THEN** verification and replay reject the current observation

#### Scenario: Extra return
- **WHEN** a same-build template supplies the expected first value plus an extra return
- **THEN** the verifier rejects the template

#### Scenario: Historical false marker
- **WHEN** a known older capture uses the original ambiguous encoding
- **THEN** the verifier can diagnose a historical sample without giving current credit
