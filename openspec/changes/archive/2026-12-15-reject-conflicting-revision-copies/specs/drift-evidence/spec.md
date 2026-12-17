## ADDED Requirements

### Requirement: Detect duplicate revision numbers on disk
Release checks SHALL compare files with the same run folder and numeric revision in export form, preserving all originals.

#### Scenario: Conflicting filenames
- **WHEN** two filenames represent one revision and their exported contents differ or either copy is unreadable
- **THEN** status identifies both files and release checks count one conflict for that pair, including any logged collision

#### Scenario: Equivalent copies
- **WHEN** two copies differ only in the card currently being viewed
- **THEN** the copies do not establish a conflict

### Requirement: Current step agreement in drift text
Required evidence reports SHALL present agreement by client and step separately from the historical score.

#### Scenario: Multiple results for one step
- **WHEN** a step has two current finished matches
- **THEN** it counts once and any additional current conflict removes its credit
