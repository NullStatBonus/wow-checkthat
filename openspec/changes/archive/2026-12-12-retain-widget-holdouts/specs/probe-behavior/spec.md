## ADDED Requirements

### Requirement: Separate historical widget comparisons from release evidence
The verifier SHALL distinguish provenance mismatches from differences in click order, final anchor, edit callbacks and text insertion. Packaged tests SHALL exercise both clients against independent historical samples without granting live credit.

#### Scenario: Changed field across builds
- **WHEN** a complete probe and simulator have different builds and edit callbacks
- **THEN** the release report names both differences without exposing callback payloads and marks the reading incompatible

#### Scenario: Same fields across builds
- **WHEN** the historical observation has the same behavior as a newer or older simulator
- **THEN** the historical field comparison passes but cannot establish live verification across builds

#### Scenario: Missing packaged behavior
- **WHEN** a client lacks a packaged observation or the observation uses a different simulator build from the pilot
- **THEN** toolkit validation fails
