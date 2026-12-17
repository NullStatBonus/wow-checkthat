## ADDED Requirements

### Requirement: Check matching pilot copies

The verifier SHALL run pilot fault checks on the submitted RowCheck directory when the compiled plan matches the bundled pilot.

#### Scenario: Copied test loses its viewport assertion
- **WHEN** the copied pilot accepts a clipped label
- **THEN** the report records a surviving fault and withholds the offline pass

#### Scenario: Different project
- **WHEN** another project does not use the bundled pilot
- **THEN** pilot fault injection does not apply to it

### Requirement: Separate current writer evidence from historical comparisons

The candidate summary SHALL show whether each client and both clients together have a complete matching run saved by the candidate version.

#### Scenario: One earlier writer
- **WHEN** only one client has a matching writer
- **THEN** the ordinary comparison identifies the other client's historical evidence and strict writer review refuses a success report
