## ADDED Requirements

### Requirement: Separate static caller leads
The source inventory SHALL list other Lua callers and XML handlers independently of loaded Lua callers.

#### Scenario: Call in a skipped file and an XML handler
- **WHEN** a missing function appears only in a skipped Lua file and an inline XML script
- **THEN** the gap evidence names both files without adding a loaded caller
