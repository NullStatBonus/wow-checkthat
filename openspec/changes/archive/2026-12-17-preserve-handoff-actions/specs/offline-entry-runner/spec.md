## ADDED Requirements

### Requirement: Preserve card instructions in verification guides

The guide SHALL retain each selected card's command lines and instructions for collecting and saving its result.

#### Scenario: A command contains multiple lines
- **WHEN** a selected card supplies a multiline command
- **THEN** the guide preserves command order, line boundaries and argument spacing

#### Scenario: A player resumes an unfinished check
- **WHEN** the pending card requires cleanup after its result
- **THEN** the guide includes that cleanup without asking for a new import
