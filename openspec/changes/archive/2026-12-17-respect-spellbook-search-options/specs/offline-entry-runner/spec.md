## ADDED Requirements

### Requirement: Filter Forever player spellbook searches
Level 9 SHALL honor the four Forever spellbook search options and prefer an eligible active match.

#### Scenario: Hidden, future and inactive rows
- **WHEN** a search omits the corresponding inclusion flag
- **THEN** those rows are excluded and a miss returns no values

#### Scenario: Spell inside a flyout
- **WHEN** a requested spell belongs to an eligible flyout and flyouts are included
- **THEN** the search can return its player slot and the slot metadata identifies the flyout
