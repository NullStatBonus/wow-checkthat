## MODIFIED Requirements

### Requirement: Isolated table key probe
CTProbe SHALL never mark tables or generate secret keys for the manual table diagnostics. Historical key replay SHALL require complete matching readings and reject logs with forbidden CTProbe actions.

#### Scenario: A raw write differs
- **WHEN** an eligible marked table accepts a wrapped key for a raw write on only one side
- **THEN** comparison names the differing operation without exposing any key or error text

#### Scenario: Marking is unavailable
- **WHEN** a player invokes the old tablekeys command
- **THEN** the probe explains that the command is disabled and retains previous evidence

### Requirement: Measure frozen writes on scratch tables
CTProbe SHALL offer a manual out-of-combat comparison of direct writes, raw writes and metatable replacement on separate probe-owned frozen tables. It SHALL preserve saved readings on reload and compare only complete results for the exact client build.

#### Scenario: A write raises
- **WHEN** the client rejects a write to a frozen table
- **THEN** the probe records failure separately from observed table changes and continues with the other operations

#### Scenario: Combat
- **WHEN** the player requests the comparison in combat
- **THEN** the probe leaves previous observations untouched
