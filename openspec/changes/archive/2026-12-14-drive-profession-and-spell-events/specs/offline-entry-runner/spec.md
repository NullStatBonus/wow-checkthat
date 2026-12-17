## ADDED Requirements

### Requirement: Drive spellbook and panel edges
Level 9 SHALL share Era pet autocast state across legacy slot and name calls, check Forever level link by spell ID and notify repeat and panel transitions.

#### Scenario: Repeated opening
- **WHEN** two consecutive trainer snapshots are open
- **THEN** the second emits no additional show event

#### Scenario: Active spell
- **WHEN** an automatic repeat spell enters and leaves the active spell set
- **THEN** listeners receive one start and one stop
