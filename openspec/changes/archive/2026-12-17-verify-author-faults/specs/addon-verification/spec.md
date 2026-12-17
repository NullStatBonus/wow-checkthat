## ADDED Requirements

### Requirement: Check declared addon defects

Author verification SHALL support optional, named faults using existing mutation operators on isolated copies of the submitted addon. It SHALL require a supported clean scenario, the designated required check and its expected failure for each selected client. Toolkit and RowCheck controls SHALL remain independent.

#### Scenario: Constant assertion survives
- **WHEN** a test retains its label but passes after the selected defect
- **THEN** the client report identifies the surviving fault and withholds verification

#### Scenario: Wrong reason
- **WHEN** an unrelated error, unsupported answer, different check or different diagnostic explains the failure
- **THEN** the fault earns no detection credit

#### Scenario: Untrusted or stale selector
- **WHEN** the supplied selector names a non-addon file, an unknown check, an unknown operator or a site that no longer matches exactly once
- **THEN** verification rejects it without running a supplied replacement or editing the original

#### Scenario: Existing caller
- **WHEN** no author faults are requested
- **THEN** prior verification requirements and results still apply

### Requirement: Exercise mutation support in the distributable toolkit

The extracted kit SHALL list real mutations of its bundled starter addon without imports from the checkout.

#### Scenario: Missing module
- **WHEN** the mutation command cannot import its implementation or lists no applicable change
- **THEN** toolkit validation fails

### Requirement: Disclose finished disagreements during continuation

Handoffs SHALL identify conflicting current finished results before requesting more testing and preserve open progress.

#### Scenario: Conflict shares a category with an open step
- **WHEN** finished results disagree on a card in the same category or a required provider category
- **THEN** the guide holds affected work and identifies the disagreement while independent pending work can continue
