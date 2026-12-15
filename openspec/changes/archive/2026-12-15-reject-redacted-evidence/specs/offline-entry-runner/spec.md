## ADDED Requirements

### Requirement: Distinguish redacted returns from complete evidence
Measurement audits SHALL count a selected answer with any redacted value or placeholder GUID once as redacted and preserve its build and input match.

#### Scenario: Exact input with substituted text
- **WHEN** a measured return from the current build includes a privacy placeholder
- **THEN** ordinary tests keep the existing answer and the current measurement gate and offline verification reject it

#### Scenario: Nested redactions
- **WHEN** a returned table includes several redacted fields
- **THEN** the audit reports one affected call without exporting any field contents
