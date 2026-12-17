## ADDED Requirements

### Requirement: Validate complete RowCheck handoffs and report scope

The toolkit gate SHALL check each instruction in both client sections and reject unexpected lines. The RowCheck pilot SHALL reject a reported offline block or categories that disagree with unresolved steps.

#### Scenario: Extra command after a complete guide
- **WHEN** the guide contains every expected instruction followed by another card command
- **THEN** the toolkit gate rejects the guide

#### Scenario: A conflicting report claims verification
- **WHEN** the live pilot reports a category requiring checks despite no unresolved steps
- **THEN** the candidate comparison rejects the claim
