## ADDED Requirements

### Requirement: Keep duplicate checks independent of test name filters
When a required scenario runs, the gate SHALL count every registration for that scenario on the same client, including tests filtered by name in other files.

#### Scenario: Name filter hides the second definition
- **WHEN** a passing test is selected and another test for the same client and scenario is filtered out
- **THEN** the gate reports a duplicate without executing the filtered test

#### Scenario: Separate implementations for the two clients
- **WHEN** the same scenario has one applicable registration on each client
- **THEN** neither client receives a duplicate from the other client's registration
