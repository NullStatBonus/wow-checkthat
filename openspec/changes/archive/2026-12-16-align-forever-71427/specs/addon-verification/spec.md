## ADDED Requirements

### Requirement: Forever 71427 calibration baseline

The Forever 71427 simulator SHALL use its matching UI source and clean census. Current calibration replay SHALL require the matching build for every group while preserving prior value origins.

#### Scenario: Backpack tracker placement

- **WHEN** the current clean W13 observation is checked
- **THEN** both verification and replay require the backpack token under UIParent and the parent present in the scan
- **AND** the historical 71346 observation retains the ContainerFrame1 requirement

#### Scenario: Console defaults differ across contexts

- **WHEN** ordinary calls and the explicit C3 replay query the six observed world quest cache counts
- **THEN** ordinary calls use the census strings and explicit replay uses the measured absent defaults
