## ADDED Requirements

### Requirement: Replay captured bag moves by destination
I10 SHALL require both pickups and the second drop on one profile. Forever SHALL also require a return to the original bag and slot in the first trace. Replay SHALL compare the events of all captured moves independently of historical totals.

#### Scenario: Two movements on Forever
- **WHEN** an item returns to the original slot then moves to an empty slot with the same number in another bag
- **THEN** matching event traces satisfy both move requirements
