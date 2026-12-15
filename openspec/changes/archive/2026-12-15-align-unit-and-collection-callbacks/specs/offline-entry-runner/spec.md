## ADDED Requirements

### Requirement: Level 9 observable state changes
The simulator SHALL apply client-specific timing and restrictions to character and collection reads.

#### Scenario: Synchronous setters
- **WHEN** toy setters or Forever color overrides emit updates
- **THEN** listeners observe committed values before the setter returns

#### Scenario: Restricted attack power
- **WHEN** a known attack power sample is read during stat restriction
- **THEN** Forever returns a secret value and Era returns the numeric value

#### Scenario: Successive player snapshots
- **WHEN** the first snapshot after initialization or reset has populated the resource listeners
- **THEN** later snapshots report health, maximum health, active power and level changes independently
