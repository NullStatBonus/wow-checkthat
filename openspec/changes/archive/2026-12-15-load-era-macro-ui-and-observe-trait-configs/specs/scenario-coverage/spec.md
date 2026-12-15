## ADDED Requirements

### Requirement: Observe Era generic configs and active selection
The observer SHALL exercise Era generic config additions, deletions and active player specialization changes.

#### Scenario: Change unlocked specialization
- **WHEN** a snapshot selects a different unlocked specialization in the same group
- **THEN** the observer sees both the player unit event and the active specialization event
