## ADDED Requirements

### Requirement: Forever refresh build isolation
The probe SHALL support Forever 1.60.1 builds 71346 and 71427 on interface 16001 and store readings by actual build. Both builds SHALL use the same reference item IDs and completeness checks.

#### Scenario: Interrupted scan across builds
- **WHEN** a user starts an item scan on 71427 after a partial scan on 71346
- **THEN** the probe reads the reference IDs again and retains prior completed readings under their original build

### Requirement: Preview merged calibration evidence
The importer SHALL preview the same merge as import without writing a file. Candidate validation SHALL run without inherited name filters and require the complete reviewed load sample.

#### Scenario: Current scene with historical census
- **WHEN** a new scene complements another scene on the same build and profile but the census is older
- **THEN** the preview includes both scenes and reports the mismatch without awarding replay credit
