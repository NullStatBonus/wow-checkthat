## ADDED Requirements

### Requirement: Shared survey answer scale
Level 9 SHALL accept a nonempty dense list of nonempty labels in player.gmSurveyAnswers for one or more survey questions without individual answers on Era and Forever.

#### Scenario: Shared answer scale
- **WHEN** an author configures three shared labels
- **THEN** GMSurveyNumAnswers() reports three as chosen, every question exposes the third label at index three and submission rank two selects it

#### Scenario: Individual answers
- **WHEN** questions have individual answer lists
- **THEN** the count remains unknown and mixing in a shared list fails validation before state changes
