## MODIFIED Requirements

### Requirement: Retained secret key audit
At level 9 on Era and Forever, an explicit clean check SHALL report retained secret keys on tables marked DisallowSecretKeys without exposing key contents or promoting the API from defaulted.

#### Scenario: Raw assignment persists
- **WHEN** a marked table retains a secret proxy as a key after raw assignment
- **THEN** the clean check fails even when taint is allowed

#### Scenario: Secret value has an ordinary key
- **WHEN** the marked table has only ordinary keys and a secret value
- **THEN** the key audit passes
