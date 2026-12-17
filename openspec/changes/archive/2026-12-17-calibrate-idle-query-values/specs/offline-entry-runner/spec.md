## ADDED Requirements

### Requirement: Compare idle answers field by field
The level 9 candidate replay SHALL check recorded fields for empty weapon enchant slots, idle arena status, unit server and battle pet queries, file ID checks and item eligibility with matching pet presence on both clients.

#### Scenario: Enchant slot missing between populated slots
- **WHEN** an addon checks the twelve weapon enchant fields with an empty off hand
- **THEN** fields five through eight are false followed by three nils and later fields keep their positions

#### Scenario: Equipment eligibility uses instant item metadata
- **WHEN** the active item provider supplies a weapon slot for one item and a non-equipment token for another
- **THEN** the first item is equippable and the second is not

#### Scenario: No focus
- **WHEN** no focus exists
- **THEN** the same-server query returns true and the battle pet level query returns one nil
