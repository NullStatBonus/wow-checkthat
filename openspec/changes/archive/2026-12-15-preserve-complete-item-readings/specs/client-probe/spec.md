## ADDED Requirements

### Requirement: Preserve finished item field readings

The importer SHALL accept only finished, nonempty item field scans with valid numeric item rows. A pending scan SHALL leave earlier measurements attributed to their original build.

#### Scenario: Interrupted scan on a newer client
- **WHEN** a saved file contains a partial or empty item scan after a completed scan
- **THEN** the importer keeps the previous item rows and their source build
- **AND** the newer build receives no item readiness credit

#### Scenario: Corrupt packed field
- **WHEN** an item row contains an invalid field or nonnumeric value
- **THEN** the importer rejects the row before writing and verification withholds calibration credit
