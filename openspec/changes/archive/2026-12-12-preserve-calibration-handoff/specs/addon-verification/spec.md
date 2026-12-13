## ADDED Requirements

### Requirement: Retain finished checks during calibration
The verifier SHALL identify unopposed finished matches on the probe build as pending calibration when they remain unresolved against the simulator. These matches SHALL NOT establish release verification or independently prompt another player run.

#### Scenario: Player closes the run
- **WHEN** the run ends with matching steps for the probe build and the simulator uses another build
- **THEN** the guide requests a calibration recheck without asking for a fresh import

#### Scenario: Conflicting finished result
- **WHEN** a matching probe build run and a partial result cover the same step
- **THEN** the verifier keeps that step out of pending calibration
