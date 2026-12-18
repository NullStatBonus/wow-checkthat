# Spec Delta

## ADDED Requirements

### Requirement: Schedule independent clients together

Blizzard UI verification, inventory and offline checks SHALL schedule independent work concurrently across all selected clients by default. Results SHALL retain the existing client and file order. Single-client requests, explicit worker limits and fail-fast behavior SHALL remain supported.

#### Scenario: Configured clients overlap

- **WHEN** multiple clients are configured
- **THEN** independent work for each client can begin before the first finishes
- **AND** shared results include every selected client exactly once in deterministic order

#### Scenario: One client fails

- **WHEN** any client fails validation or execution
- **THEN** the combined check cannot succeed even when every other client succeeds

#### Scenario: Independent addon files

- **WHEN** several files run on multiple clients with enough workers
- **THEN** the first file on each client is scheduled before additional files on the first client
- **AND** ordered output matches the serial run

#### Scenario: Pinned package verification

- **WHEN** CI or release verification checks a toolkit archive against the pinned UI
- **THEN** the inventory and packaged checks start independently after all source pins, templates and layouts pass validation
- **AND** both checks must succeed before the command writes a new environment file
