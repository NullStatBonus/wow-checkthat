## ADDED Requirements
### Requirement: Observe storage changes
The harness SHALL deliver mail, trade, bag, inventory alert and bank callbacks from modeled actions and snapshot changes.

#### Scenario: Move an item from a bank slot
- **WHEN** the item moves to the backpack
- **THEN** the listener receives the changed bank slot and returning an item to the same slot produces no slot change

#### Scenario: Change an offered item
- **WHEN** a recipient changes a trade slot
- **THEN** the callback identifies that slot and repeating the same offer produces no second update

#### Scenario: Clear a paid draft
- **WHEN** the server accepts a paid draft
- **THEN** money listeners see the cleared amount and a failed submission retains the draft
