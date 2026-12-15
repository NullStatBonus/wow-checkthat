## ADDED Requirements

### Requirement: Era legacy search request tracing
Level 9 SHALL allow an explicit Era browse fixture to record ordered legacy search requests as chosen intent without changing finder state.

#### Scenario: Addon browses with the configured IDs
- **WHEN** the addon requests a matching search followed by sorting, refresh, comment and leave
- **THEN** the trace retains each call and its arguments without updating the joined ID or emitting replies

#### Scenario: Unsupported selection
- **WHEN** the addon requests a different dungeon or tracing is off
- **THEN** the call remains defaulted and creates no trace entry
