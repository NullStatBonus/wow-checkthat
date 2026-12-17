## ADDED Requirements

### Requirement: Dungeon finder restrictions
At level 9 both clients SHALL expose dungeon eligibility, member lock reasons and role availability from the active group and dungeon scenario.

#### Scenario: Another member blocks the group
- **WHEN** only a party member has a lock for the dungeon
- **THEN** the group cannot join but the player remains eligible
- **AND** the player occupies the first lock row regardless of leadership

#### Scenario: Selected dungeons restrict a role
- **WHEN** some selected slots restrict a role
- **THEN** the role remains available with a warning until every selected slot restricts it
- **AND** invite queries return distinct numeric reasons while dungeon queries return copied reason records

#### Scenario: End the role check
- **WHEN** an active role check is cleared
- **THEN** the client sends one hide event and removes the selected slots
