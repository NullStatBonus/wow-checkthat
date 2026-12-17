## ADDED Requirements

### Requirement: Era player snapshot listeners
Level 9 SHALL deliver Era honor, faction and gliding changes from explicit snapshots.

#### Scenario: Same player changes
- **WHEN** an eligible neutral player becomes Horde or Alliance or an enabled player's explicit honor amount changes
- **THEN** listeners receive the corresponding success boolean or player token without an inferred level update

#### Scenario: Era glide listener samples
- **WHEN** two consecutive consistent samples specify both glide booleans
- **THEN** only changed values trigger callbacks and the glide query stays absent
