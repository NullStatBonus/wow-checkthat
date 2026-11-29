## ADDED Requirements

### Requirement: Step words tell the client from the character
In the Categories window step list, a step for the other client SHALL say "not for this client", and a step whose class or profession requirement this character does not meet (`unmet: inapplicable`) SHALL say "does not apply".

#### Scenario: A Mage step on a Warrior
- **WHEN** a category holds a step that needs a Mage and the character is a Warrior
- **THEN** its row says "does not apply"
