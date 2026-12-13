## ADDED Requirements

### Requirement: Offline commerce requests and order transitions

Level 9 SHALL keep ordinary crafting separate from claimed orders, use local auction and tooltip records and honor cancellation of order query callbacks.

#### Scenario: Cancel a pending order request

- **WHEN** the caller cancels the callback before the next advance
- **THEN** the canceled response does not publish a new page or invoke the callback

#### Scenario: Craft a different recipe

- **WHEN** the character tries a recipe that differs from the claimed order
- **THEN** the order remains unfulfilled and available for the correct recipe
