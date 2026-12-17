## ADDED Requirements

### Requirement: Reuse complete game rule readings
CTProbe SHALL use the gap manifest for manual reads and share complete Forever M4 functions with the values collector without additional queries or replacement of existing measurements.

#### Scenario: Valid M4 reading
- **WHEN** every rule for a missing function returns one value of the expected type
- **THEN** the existing values importer can read that function for the same build, including false results

#### Scenario: Ambiguous measurement
- **WHEN** a rule fails or returns extra values
- **THEN** M4 keeps its gap reading and leaves that function out of the values collection

#### Scenario: Off-track reader
- **WHEN** a manual request names a reader outside the current client's manifest
- **THEN** CTProbe rejects it before scheduling any query
