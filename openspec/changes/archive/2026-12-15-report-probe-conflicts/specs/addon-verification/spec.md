## ADDED Requirements

### Requirement: Separate probe conflicts from simulator evidence
When the builds differ, the verification report SHALL list probe-build conflicts by step independently of simulator-build evidence. The guide SHALL request export review before asking the player to repeat or end a run with a category or order conflict on either build.

#### Scenario: A pass on the simulator build and a partial on the probe build
- **WHEN** both runs match the plan and addon version
- **THEN** the guide identifies the partial on the probe build without awarding it credit

#### Scenario: Inconsistent order in the probe build export
- **WHEN** a finished or open probe-build result is missing from its saved step order
- **THEN** the guide withholds import, focus and end instructions for that client
