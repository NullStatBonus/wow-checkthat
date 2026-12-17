## ADDED Requirements

### Requirement: Isolated game mode events
Catalog coverage SHALL defer HARDCORE_DEATHS and SHOW_END_OF_MATCH_UI only with exact-build false evidence for their respective Hardcore and Plunderstorm modes.

#### Scenario: Inactive mode
- **WHEN** matching evidence reports both modes inactive
- **THEN** player deaths and shared game mode updates remain in scope
