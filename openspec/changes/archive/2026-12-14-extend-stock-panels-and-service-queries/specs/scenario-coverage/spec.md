## ADDED Requirements

### Requirement: Distinguish pet and player talent previews
Era talent previews SHALL dispatch the corresponding player or pet event with talent, tab, group and points.

#### Scenario: Preview a pet talent
- **WHEN** an Era addon allocates an available pet point
- **THEN** the pet preview callback receives four values and the player preview is unchanged
