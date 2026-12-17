## ADDED Requirements

### Requirement: Isolated table key probe
CTProbe SHALL check table key behavior only on an explicit out-of-combat request using new probe-owned tables. Comparison SHALL require all 24 operation flags on the matching client revision and build.

#### Scenario: A raw write differs
- **WHEN** a marked table accepts a wrapped key for a raw write on only one side
- **THEN** comparison names the differing operation without exposing any key or error text

#### Scenario: Marking is unavailable
- **WHEN** the client refuses the table option
- **THEN** the reading remains incomplete and supplies no agreement
