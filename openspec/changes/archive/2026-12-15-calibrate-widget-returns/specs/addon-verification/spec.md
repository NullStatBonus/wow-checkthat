## ADDED Requirements

### Requirement: Fresh widget call contracts
The level 9 runner SHALL distinguish zero returns from one nil and reproduce measured missing-argument errors. Verification SHALL require matching idle protection results and fresh geometry for the recorded types.

#### Scenario: Anonymous widget before anchoring
- **WHEN** an addon reads its name and left edge
- **THEN** the name returns one nil and the edge returns zero values
