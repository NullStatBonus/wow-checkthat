## ADDED Requirements

### Requirement: Detect stale choices across deferred work

The paired suite SHALL isolate each defect by exact case name and detect superseded requests on both clients.

#### Scenario: An earlier item request fails
- **WHEN** the addon requests another item before receiving the first failure
- **THEN** both simulated replies reach the clean addon and the replacement item becomes ready
- **AND** accepting the first reply for the second item fails the status assertion

#### Scenario: A protected button receives two changes during combat
- **WHEN** the addon selects a pet and then a target before combat ends
- **THEN** the protected button retains its original unit until combat ends and applies only the target
- **AND** retaining the first request fails the unit assertion
