## ADDED Requirements

### Requirement: Observe scenario transitions independently of perks
Coverage SHALL exercise configured scenario snapshots on each client with ScenarioInfo independently of the perks service.

#### Scenario: Era scenario callback evidence
- **WHEN** the event observer exercises Era scenario fixtures
- **THEN** it can record map, spell, criteria, stage and completion callbacks without enabling gameplay
