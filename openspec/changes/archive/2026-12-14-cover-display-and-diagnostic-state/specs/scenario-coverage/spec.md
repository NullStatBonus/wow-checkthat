## ADDED Requirements

### Requirement: Trading Post currency event scope
Coverage SHALL defer the vendor currency refresh on matching disabled Trading Post evidence only.

#### Scenario: Vendor is unavailable
- **WHEN** the active build reports Trading Post availability false
- **THEN** shared currency and activity updates stay active and the raw vendor gap stays visible
