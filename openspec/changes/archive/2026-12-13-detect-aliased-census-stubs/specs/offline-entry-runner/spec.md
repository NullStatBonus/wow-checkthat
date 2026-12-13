## ADDED Requirements

### Requirement: Generated function aliases and active gap reports
The inventory SHALL identify copied generated stubs by function identity and report active gaps by reason and API category.

#### Scenario: A template references a generated global
- **WHEN** a template stores a generated stub under a different path
- **THEN** the probe reports a stub with its original name and awards no behavior credit

#### Scenario: Empty functions appear in an inventory
- **WHEN** an inventory includes client hooks, other empty Blizzard functions, typed defaults and stubs
- **THEN** active gap totals separate those groups and exclude deferred, modeled and measured rows
