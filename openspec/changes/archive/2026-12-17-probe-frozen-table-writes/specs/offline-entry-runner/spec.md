## ADDED Requirements

### Requirement: Measure frozen writes on scratch tables
CTProbe SHALL offer a manual out-of-combat comparison of direct writes, raw writes and metatable replacement on separate probe-owned frozen tables together with the existing table key check.

#### Scenario: A write raises
- **WHEN** the client rejects a write to a frozen table
- **THEN** the probe records failure separately from observed table changes and continues with the other operations

#### Scenario: Combat
- **WHEN** the player requests the comparison in combat
- **THEN** the probe leaves previous observations untouched
