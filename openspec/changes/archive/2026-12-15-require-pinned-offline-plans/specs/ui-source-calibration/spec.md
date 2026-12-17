## ADDED Requirements

### Requirement: Require pinned sources for offline plans on request

The offline plan command SHALL accept an opt-in source requirement for level 9. Each selected TOC SHALL identify a matching pinned client and JUnit SHALL identify its commit.

#### Scenario: Both clients load the same helper
- **WHEN** the plan requests both clients and checks a Blizzard helper before and after reload
- **THEN** each client reports its own pin and minimum provider count across loads

#### Scenario: Source comparison fails
- **WHEN** a selected load has no providers or records a source error
- **THEN** the opted-in command reports a failing JUnit case even if plan assertions passed
