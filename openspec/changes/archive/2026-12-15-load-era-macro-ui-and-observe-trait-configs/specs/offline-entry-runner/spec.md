## ADDED Requirements

### Requirement: Era stock macro editor load
Level 9 SHALL load the available pinned Classic macro editor through its own TOC and XML on demand.

#### Scenario: Stock editor requested
- **WHEN** the caller loads Blizzard_MacroUI with the pinned Era source
- **THEN** the editor and its save handler exist before the addon loaded event

### Requirement: Era generic configuration lifecycle
Level 9 SHALL publish generic configuration additions and removals between explicit maps independently of class loadout access.

#### Scenario: Replace a complete generic configuration
- **WHEN** a complete generic configuration replaces another ID
- **THEN** the listener receives the new detached record, the removed ID and one list update
