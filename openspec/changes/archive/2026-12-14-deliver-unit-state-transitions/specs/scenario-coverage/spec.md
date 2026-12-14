## ADDED Requirements

### Requirement: Observe unit state changes
The fixture SHALL exercise player resources, healing, death, vehicle entry, spell delays and changes to interruptibility through simulator actions.

#### Scenario: A spell becomes interruptible
- **WHEN** an active cast loses its interruption protection
- **THEN** the fixture records the resulting interruptible callback with its triggering action
