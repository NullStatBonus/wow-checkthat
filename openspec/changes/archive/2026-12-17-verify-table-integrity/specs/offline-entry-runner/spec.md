## ADDED Requirements

### Requirement: Table integrity during forced verification
Forced level 9 verification SHALL fail a test if a retained frozen table changed or a table marked DisallowSecretKeys retains a secret key at a load boundary.

#### Scenario: Frozen write before reload
- **WHEN** a test changes an existing frozen field and reloads without calling the clean check
- **THEN** verification fails even if the test opted out of handled errors

#### Scenario: Secret key at exit
- **WHEN** a marked table retains a secret key at test completion
- **THEN** verification reports the violation without including the key or value
