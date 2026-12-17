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

### Requirement: Detect duplicate revision numbers on disk
Release checks SHALL compare files with the same run folder and numeric revision in export form, preserving all originals.

#### Scenario: Conflicting filenames
- **WHEN** two filenames represent one revision and their exported contents differ or either copy is unreadable
- **THEN** status identifies both files and release checks count one conflict for that pair, including any logged collision

#### Scenario: Equivalent copies
- **WHEN** two copies differ only in the card currently being viewed
- **THEN** the copies do not establish a conflict

### Requirement: Current step agreement in drift text
Required evidence reports SHALL present agreement by client and step separately from the historical score.

#### Scenario: Multiple results for one step
- **WHEN** a step has two current finished matches
- **THEN** it counts once and any additional current conflict removes its credit

### Requirement: Check saved assertion identity

Strict drift and failed fact extraction SHALL reject a required outcome whose recorded kind, source, label or scope conflicts with its assertion. Missing identity fields SHALL retain positional attribution.

#### Scenario: Different scopes
- **WHEN** a run-wide check has a failed outcome marked with attempt scope
- **THEN** the outcome cannot confirm a predicted failure or provide a regression fixture

#### Scenario: Passing outcome without details
- **WHEN** a passing outcome omits identity fields
- **THEN** the existing checks for plan, position, result and run provenance still apply

### Requirement: Offer reproducible recording commands
Drift capture SHALL use the recording suggestion filter and preserve literal text. It SHALL keep missing globals separate from commands.

#### Scenario: Omitted arguments
- **WHEN** a test reports an empty call without a recoverable argument list
- **THEN** no command is produced for that call

#### Scenario: A later eligible observation
- **WHEN** an ineligible call precedes a recordable call to the same API
- **THEN** the first eligible call appears once with its recorded arguments
