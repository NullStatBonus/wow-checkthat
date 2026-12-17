## ADDED Requirements

### Requirement: Observe Era player transition events
The event probe SHALL exercise explicit Era changes independently of unavailable game calls.

#### Scenario: Era listener coverage
- **WHEN** the probe supplies eligible faction, honor and complete glide transitions
- **THEN** listeners observe faction success, honor XP, glide capability and gliding callbacks
