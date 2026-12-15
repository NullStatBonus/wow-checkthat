## ADDED Requirements

### Requirement: Verify reused row actions and cached tooltip content
The paired suite SHALL require both clients to detect a stale row click target and replacement of existing tooltip content.

#### Scenario: Click after reusing a row
- **WHEN** the label changes from 17 to 31 but the click callback retains 17
- **THEN** the initial click and updated label pass and the second click fails with the stale item ID

#### Scenario: Tooltip annotation replaces stock lines
- **WHEN** the addon sets the title instead of appending its annotation
- **THEN** the item title is present before the annotation and the expected line count increase fails
