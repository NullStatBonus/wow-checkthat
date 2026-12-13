## ADDED Requirements

### Requirement: Stateful guild interactions

Level 9 SHALL preserve guild permissions and route interactions using each client’s supported controls.

#### Scenario: Switching tabs on Era

- **WHEN** the guild tab opens from an already visible Friends panel
- **THEN** the roster reflects the selected view and the player can return to the Friends list

#### Scenario: Deferred rename responses

- **WHEN** a Forever guild rename request succeeds
- **THEN** the response reaches the pending callback on the next simulated tick and refund eligibility uses the panel clock

#### Scenario: Hidden bank tab

- **WHEN** a hidden tab contains text and transactions
- **THEN** neither query exposes the records

#### Scenario: Withdrawing a stack

- **WHEN** a guild bank stack moves into a bag with a finite withdrawal allowance
- **THEN** only a successful move consumes the allowance and a full bag leaves the source unchanged

#### Scenario: Repair limit

- **WHEN** a guild repair exceeds the available allowance
- **THEN** neither the character nor the guild pays and durability remains unchanged

#### Scenario: Contributor response

- **WHEN** a Forever test requests an uncached guild achievement member list
- **THEN** the list becomes visible on the next tick and only for the requested achievement
