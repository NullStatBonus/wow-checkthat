## ADDED Requirements

### Requirement: Equipment warning decisions
Level 9 SHALL keep a refundable or bound tradeable item pending when an addon requests its equipment by name.

#### Scenario: Cancel a refundable item
- **WHEN** the addon cancels the pending destination slot
- **THEN** the source retains its refund eligibility and a later acceptance cannot equip it

#### Scenario: Accept a trade warning
- **WHEN** the pending source remains valid and the matching slot is accepted
- **THEN** the item loses its trade window and moves to that slot

### Requirement: External service warning attribution
The offline callback inventory SHALL exercise explicit auction, chat and bag overflow notices separately from local item actions.

#### Scenario: Optional auction identifier
- **WHEN** a formatted auction notification omits its auction identifier
- **THEN** the addon receives only the notification code and text
