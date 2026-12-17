## ADDED Requirements

### Requirement: Resume filtered aura slot batches
Level 9 SHALL preserve filtered slot order across pages of a stable aura fixture and isolate returned points from later queries.

#### Scenario: Multiple batches
- **WHEN** more matches exist than a positive batch size permits
- **THEN** the first result resumes the query at the next match
- **AND** the last page starts with nil even when its batch is full

#### Scenario: Mutable points
- **WHEN** an addon changes a returned points list
- **THEN** a fresh lookup reads the original fixture values
