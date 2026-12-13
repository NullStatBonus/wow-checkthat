## ADDED Requirements

### Requirement: Interface controls preserve state across updates

Level 9 SHALL apply supported settings, target and Edit Mode updates on both clients and preserve the fixture's panel registrations when loading local definitions.

#### Scenario: Resize a chat frame

- **WHEN** Edit Mode changes the component dimensions together
- **THEN** the combined change produces one position update

#### Scenario: Load partial currency and mail source

- **WHEN** currency and mail definitions run without the complete panel manager
- **THEN** they leave existing currency and mail registrations intact

#### Scenario: Page through Forever mail

- **WHEN** the mouse wheel selects a disabled page button
- **THEN** the inbox stays on the current page

#### Scenario: Finish a Forever swing

- **WHEN** an out-of-range update arrives during an active timer
- **THEN** the indicator waits for expiration before dimming and stops its update script

#### Scenario: Prioritize a Forever aura tooltip

- **WHEN** the queue has space and a new priority aura replaces the current tooltip
- **THEN** the previous timer is cancelled and waiting entries keep their relative order
