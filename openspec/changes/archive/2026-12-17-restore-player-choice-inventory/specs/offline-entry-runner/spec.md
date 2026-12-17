## ADDED Requirements

### Requirement: Demand-loaded player choice method inventory

Level 9 SHALL expose Forever player choice methods only after the panel loads, prefer pinned implementations and distinguish declarations from behavior in the standalone comparison.

#### Scenario: Panel loads
- **WHEN** Blizzard_PlayerChoice loads on Forever
- **THEN** the reviewed mixin and popup callbacks exist before ADDON_LOADED
- **AND** coverage checks each method and reports unimplemented callbacks as stubs

#### Scenario: Panel unavailable
- **WHEN** the panel is absent or a load fails
- **THEN** the load publishes no method declarations
