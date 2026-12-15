## ADDED Requirements

### Requirement: Restricted tutorial combat readback
Level 9 SHALL expose chosen tutorial aura fields only during a restricted Forever tutorial combat callback.

#### Scenario: Nested aura refresh
- **WHEN** an aura callback supplies a nested refresh
- **THEN** the nested handler sees its own fields and the outer handler regains its original fields on return
