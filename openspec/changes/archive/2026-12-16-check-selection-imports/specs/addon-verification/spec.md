## ADDED Requirements

### Requirement: Selection history across imports

Explicit selection import SHALL compare both fresh observations with same-build diagnostics and prior fully specified observations before replacement.

#### Scenario: A diagnostic contradicts a fresh observation

- **WHEN** the measured reactions agree but the recorded outputs differ
- **THEN** explicit pair import fails before writing the bundle

#### Scenario: An earlier import has only forward reactions

- **WHEN** both new observations are complete and reproduce every old partial result
- **THEN** the separate merged set uses the new pair and preserves other scenes
