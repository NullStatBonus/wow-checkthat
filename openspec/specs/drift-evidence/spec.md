# drift-evidence Specification

## Purpose
Compare offline predictions with attributable in-game results and identify gaps in the evidence.

## Requirements

### Requirement: Compare predictions against attributable runs
The drift command SHALL match plan and test client aliases and attribute stale counts only to the corresponding client.

#### Scenario: Mixed predictions
- **WHEN** a plan predicts pass for era and a test predicts failure for classic-era on the same step
- **THEN** the combined prediction is failure and is compared once for that run

#### Scenario: Older addon
- **WHEN** only Era has a stale run
- **THEN** Forever reports zero stale runs

### Requirement: Verify complete evidence on request
The command SHALL offer an opt-in gate requiring agreement on every prediction with required outcomes for the specified addon version, compiled plan and client census build.

#### Scenario: Partial result
- **WHEN** a pass prediction meets only a partial result
- **THEN** the legacy score counts agreement and the evidence gate fails

#### Scenario: Missing or stale evidence
- **WHEN** a client lacks a current comparison for any predicted step
- **THEN** the gate fails and reports the gap

### Requirement: Reconcile finished and open evidence
The strict evidence gate SHALL require a finished matching run per prediction and reject conflicting current attempts or unreadable newer revisions.

#### Scenario: Open pass
- **WHEN** the only match belongs to an open run
- **THEN** report open-matched and a missing finished comparison

#### Scenario: Conflicting open result
- **WHEN** a finished pass and a current open partial exist for the same step
- **THEN** the evidence is incomplete

#### Scenario: Damaged revision
- **WHEN** a newer revision cannot be read
- **THEN** the evidence gate fails even if the older revision passed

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
