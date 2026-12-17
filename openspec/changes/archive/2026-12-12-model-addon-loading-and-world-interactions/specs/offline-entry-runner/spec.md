## ADDED Requirements

### Requirement: Offline dependency and interaction state

The level 9 client SHALL resolve dependency queries from the client-specific TOC, and supported travel, equipment and input queries from current simulated state.

#### Scenario: Inspect a dormant addon

- **WHEN** an addon reads another addon's dependencies before loading it
- **THEN** the dependency names are returned in declared order without running addon code or firing ADDON_LOADED

#### Scenario: Failed dependency

- **WHEN** a dependency raises an error during its load
- **THEN** its error state remains queryable separately from the parent addon's state
