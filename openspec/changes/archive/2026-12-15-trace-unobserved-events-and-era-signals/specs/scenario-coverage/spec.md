## ADDED Requirements

### Requirement: Unobserved event source evidence
The pinned UI source report SHALL list unobserved events with scope, gate, usage and manifest payload evidence separately from delivery.

#### Scenario: An event literal appears in multiple files
- **WHEN** loaded and excluded Lua files reference an unobserved event
- **THEN** their paths appear in separate columns and comments and generated API documents supply no references

#### Scenario: Wrong event source revision
- **WHEN** the manifest names a different source pin
- **THEN** inventory setup rejects the mismatch
