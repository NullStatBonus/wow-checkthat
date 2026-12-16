## ADDED Requirements

### Requirement: Inspect the selected friendly target at watch start
Focused watch SHALL check a preselected friendly NPC for the reaction diagnostic without emitting a target change or writing a calibration scene.

#### Scenario: Target already selected
- **WHEN** watch starts with a qualifying NPC selected
- **THEN** the probe preserves the first diagnostic for its reaction and selection pair and leaves existing calibration alone

#### Scenario: Reading unavailable
- **WHEN** a friendly target diagnostic lacks the reverse reaction or raises an exception
- **THEN** the probe reports the reason once per watch without identifying the target or copying exception text
