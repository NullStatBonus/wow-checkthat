## ADDED Requirements

### Requirement: Guard the release evidence folder
Both release evidence checks SHALL reject logged revision collisions and unreadable refusal indexes. An ambiguous folder SHALL direct reviewers to inspect evidence before requesting player actions.

#### Scenario: Same revision with two verdicts
- **WHEN** collection or import receives different content under a stored run ID and revision
- **THEN** the original stays intact, status identifies the collision and the release checks reject the folder
- **AND** repeat warnings about that pair count once

#### Scenario: Older refusal
- **WHEN** a lower refusal and a lower readable revision follow a newer refusal
- **THEN** the newer refusal remains in force

#### Scenario: Damaged refusal index
- **WHEN** the index is malformed
- **THEN** collection leaves it untouched and strict reports flag unreadable evidence

#### Scenario: Interrupted index replacement
- **WHEN** replacing the index fails
- **THEN** the prior index remains intact
