## ADDED Requirements

### Requirement: Replay the first dropdown open
Level 9 SHALL start stock dropdown lists hidden and exclude census placeholders from child traversal.

#### Scenario: Initialize and open a menu
- **WHEN** an addon initializes a fresh dropdown, opens it and closes it
- **THEN** the list emits OnShow followed by OnHide with no prior hide

#### Scenario: Enumerate the dropdown template
- **WHEN** an addon enumerates direct children on a fresh UIDropDownMenuTemplate
- **THEN** only its button appears
