## ADDED Requirements

### Requirement: Exercise world and encounter changes
The listener fixture SHALL exercise indoor movement, player death and recovery, changes to unit identity attributes and threat, boss roster changes and encounter results.

#### Scenario: Encounter ends
- **WHEN** a completed encounter clears its final boss slot
- **THEN** the listener observes both the result and a roster change
