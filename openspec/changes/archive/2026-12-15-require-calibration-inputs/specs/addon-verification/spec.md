## ADDED Requirements

### Requirement: Require calibration inputs before awarding live credit
Verification SHALL require measured value templates and the core level 9 calibration readings on each client before crediting its live result.

#### Scenario: Matching headers with missing evidence
- **WHEN** a bundle contains no usable return records or lacks a required calibration input
- **THEN** that client loses live verification and keeps its independent offline result

#### Scenario: Duplicate readings
- **WHEN** multiple observations exist for a single-session replay
- **THEN** the verifier reports ambiguous calibration and withholds live credit
