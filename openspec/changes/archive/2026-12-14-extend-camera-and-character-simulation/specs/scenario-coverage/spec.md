## ADDED Requirements

### Requirement: Equipment and character notifications
The observer SHALL exercise equipment, achievement and talent signals on both clients and minimap, achievement search and bonus criteria updates on Forever.

#### Scenario: Simultaneous hand changes
- **WHEN** a snapshot replaces both hand items
- **THEN** one weapon slot notification reaches listeners

#### Scenario: Changed minimap visibility
- **WHEN** a known vignette changes its minimap visibility
- **THEN** the event supplies its GUID and new visibility
