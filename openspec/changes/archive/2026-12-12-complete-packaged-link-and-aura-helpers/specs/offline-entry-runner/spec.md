## ADDED Requirements

### Requirement: Template registrations survive level 9 initialization

The runner SHALL provide working registration methods before template load handlers execute and preserve the registered unit filters.

#### Scenario: Unit event registered on load

- **WHEN** a template registers a unit event for the player and target before CreateFrame returns
- **THEN** the resulting frame reports both units in order and ignores a pet event

#### Scenario: Forever custom aura container

- **WHEN** an enabled visible container adds an aura group and a slot for a unit
- **THEN** group frame allocation is independent of the display limit
- **AND** an aura update refreshes the selected icons after filtering and sorting

### Requirement: Item references and live identity

Level 9 SHALL distinguish a slot-backed item from an item identified by a synthetic GUID.

#### Scenario: Item moved and reloaded

- **WHEN** a bag item is equipped and the same character reloads
- **THEN** the original GUID identifies the equipped record and a replacement in the bag has a different identity

#### Scenario: Item link and comparison

- **WHEN** an item link reaches the unmodified item handler and equipped comparison data is available
- **THEN** the runner shows the item reference tooltip and exposes the comparison through the client-specific comparison helper

### Requirement: Callback registration and high-use helper evidence

Level 9 SHALL separate callback registration from successful dispatch and distinguish modeled behavior from measured data in coverage.

#### Scenario: Callback added during dispatch

- **WHEN** a bound callback adds another callback and triggers the same event recursively
- **THEN** the new callback waits until the outermost dispatch finishes
- **AND** a callback removed before that point stays unregistered

#### Scenario: Table supplied by the harness

- **WHEN** a callable table consists entirely of modeled harness methods
- **THEN** the coverage probe classifies the table as modeled
- **AND** an independently hookable empty target remains defaulted for direct calls
