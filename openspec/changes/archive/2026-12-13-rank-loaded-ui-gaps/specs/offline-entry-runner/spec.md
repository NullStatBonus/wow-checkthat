## ADDED Requirements

### Requirement: Equipped item requests
At level 9 the runner SHALL record equipped item use requests in the existing item request list.

#### Scenario: Use an occupied slot
- **WHEN** a command requests an equipped item with an optional target
- **THEN** the list records its slot, item ID and target and preserves the equipment

#### Scenario: Use an empty slot
- **WHEN** the slot is empty
- **THEN** the list remains unchanged
