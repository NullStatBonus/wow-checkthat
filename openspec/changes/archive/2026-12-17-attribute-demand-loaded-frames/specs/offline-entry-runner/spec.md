## ADDED Requirements

### Requirement: Demand-loaded player choice frame

Level 9 SHALL create the hidden Forever player choice frame only on successful demand load. The coverage probe SHALL label the load condition.

#### Scenario: Stock UI load
- **WHEN** the Forever player choice addon loads for the first time
- **THEN** the hidden frame exists before ADDON_LOADED and uses the pinned mixin when available
- **AND** a repeated load preserves the same frame

#### Scenario: Unavailable panel
- **WHEN** the addon is disabled or absent
- **THEN** a load attempt leaves the frame absent
