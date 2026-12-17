# probe-behavior Specification

## Purpose
Compare widget behavior against a real measurement of the same build.

## Requirements

### Requirement: Preserve and reconcile observations
The development probe SHALL retain the original client build with observations across reload. The CLI SHALL compare click order, final anchor edit callbacks and inserted text against the offline probe.

#### Scenario: Client update
- **WHEN** a player reloads on a newer client
- **THEN** the original reading retains its build and cannot verify a different offline build

#### Scenario: Divergence
- **WHEN** the offline and recorded callback orders differ
- **THEN** the comparison identifies the affected field and fails

#### Scenario: Broken reading
- **WHEN** the probe lacks provenance or a required call fails
- **THEN** the comparison cannot report agreement

### Requirement: Programmatic button callbacks
Offline level 9 SHALL dispatch PreClick, OnClick and PostClick in order on Era and Forever.

#### Scenario: Default left click
- **WHEN** a test calls Button:Click() with all three scripts installed
- **THEN** each runs once in the recorded order with LeftButton

#### Scenario: Legacy button
- **WHEN** a level 8 test makes the same call
- **THEN** only OnClick runs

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
