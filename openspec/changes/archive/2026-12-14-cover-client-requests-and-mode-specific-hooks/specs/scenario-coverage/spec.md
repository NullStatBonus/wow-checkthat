## ADDED Requirements

### Requirement: Mode-specific map paths and shared stock hooks
The inventory SHALL defer only reviewed Plunderstorm paths on a matching inactive capture and identify verified empty stock callbacks without behavior credit.

#### Scenario: Shared world loot widget
- **WHEN** the capture reports Plunderstorm inactive
- **THEN** the mode-specific slot matcher is deferred and the shared click handler stays active
