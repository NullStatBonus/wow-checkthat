## ADDED Requirements

### Requirement: Align attribution with compiled addon paths
The runner SHALL use the same source directory as the TOC loader for addon event, nil read and API call attribution.

#### Scenario: Relative addon folder
- **WHEN** the TOC path starts with a relative directory component
- **THEN** levels 8 and 9 count calls from the normalized source path and earlier levels retain literal matching
- **AND** existing group mock counts remain unchanged
