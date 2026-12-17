## ADDED Requirements

### Requirement: Report independent calibration results from a partial save

A missing sample SHALL leave unrelated group comparisons in the same calibration file eligible for diagnostic matches on each client.

#### Scenario: Partial Lua, item and unit collection
- **WHEN** M7, I20 and U13 are absent and the save contains matching M6, M8, I19, U9 and U14 readings
- **THEN** the preview reports those five matches and keeps the three absent groups unresolved
