## Purpose
Combine independent signals for testing addons on Classic Era and Forever.
## ADDED Requirements
### Requirement: Distinguish observed and approximate answers
The report SHALL record the names of measured-value calls actually answered by the simulator and distinguish nearest templates from exact ones.
#### Scenario: Different argument
- **WHEN** an addon receives a nearby unit template
- **THEN** the report identifies the approximation without exposing arguments or values
### Requirement: Verify both clients
A release claim SHALL require verified critical scenarios, passing tests, no unresolved simulator gaps, successful seeded detection, replay, matching probes, build provenance and current finished plan results for both clients.
#### Scenario: Local CI only
- **WHEN** the developer requests offline checks without any live evidence
- **THEN** offline success may return zero and the combined status stays unverified
#### Scenario: Missing client
- **WHEN** only one client has a current run
- **THEN** the report identifies the outstanding checks on the other client and fails full verification
#### Scenario: Unpredicted live step
- **WHEN** no test predicts a required step
- **THEN** the gate reports the missing link and cannot silently pass
