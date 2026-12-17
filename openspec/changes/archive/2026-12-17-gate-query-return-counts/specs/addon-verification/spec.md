## ADDED Requirements

### Requirement: Verify query result counts independently
Private candidate verification SHALL compare current CTProbe query result counts with the level 9 harness on both clients while recorded answers are disabled. It SHALL require successful comparison for each client before using private evidence.

#### Scenario: Empty results lose a field
- **WHEN** a selected query returns zero results for an input with one measured nil
- **THEN** the comparison identifies the query and fails

#### Scenario: One client missing its query replay
- **WHEN** a candidate runs all required gap groups but omits the query comparison on one client
- **THEN** verification fails and identifies the missing client
