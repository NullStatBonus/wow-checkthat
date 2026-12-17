## ADDED Requirements

### Requirement: Local catalog, faction and choice displays

Level 9 SHALL use available matching Blizzard Lua to fill missing shared catalog display callbacks and Forever faction and choice templates.

#### Scenario: Virtual currency display

- **WHEN** the catalog displays a virtual currency price and an original price
- **THEN** the shared formatter adds the currency icon to both prices

#### Scenario: Renown update

- **WHEN** an unlocked Forever faction gains a renown level above one
- **THEN** the stock handler waits one simulated second before showing its banner

#### Scenario: Choice variants

- **WHEN** different power options request artwork
- **THEN** each variant receives its own texture regions and the background style cycles by layout index
