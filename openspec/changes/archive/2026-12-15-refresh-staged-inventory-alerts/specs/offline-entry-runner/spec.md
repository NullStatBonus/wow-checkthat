## ADDED Requirements

### Requirement: Explicit inventory alert refresh
Level 9 SHALL consume pending equipment alert values once on a zero-argument UpdateInventoryAlertStatus call and retain the broken item override.

#### Scenario: Multiple warnings change together
- **WHEN** a refresh changes two visible alert statuses
- **THEN** one UPDATE_INVENTORY_ALERTS handler invocation sees both new values

#### Scenario: Repair precedes refresh
- **WHEN** a repair clears an item's pending warning before the refresh
- **THEN** the refresh cannot restore that warning
