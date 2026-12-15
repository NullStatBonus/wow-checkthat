## ADDED Requirements

### Requirement: Measure named addon tail calls through client helpers
The measurement gate SHALL count recorded answers reached through a named addon namespace tail call to a model or stock helper when the caller can be identified.

#### Scenario: Addon returns a weekly reset query
- **WHEN** a named namespace function or method returns the weekly reset query directly
- **THEN** its underlying daily reset measurement contributes to the addon build counts

#### Scenario: Test calls the stock API directly
- **WHEN** a test calls the stock API directly and the addon has a field of the same name
- **THEN** the direct test call adds no measurement to the addon
