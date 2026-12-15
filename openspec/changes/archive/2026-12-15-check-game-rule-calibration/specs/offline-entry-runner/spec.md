## ADDED Requirements

### Requirement: Check Forever game rule evidence
The verifier SHALL check M4 against the matching Forever census and reject contradictions with measured game rule templates of that build.

#### Scenario: Incomplete capture
- **WHEN** the M4 rule set differs from the census or an invalid-ID control is absent
- **THEN** the bundle lacks required calibration evidence

#### Scenario: Contradictory active rule
- **WHEN** M4 records false but the same-build template for the same rule returns zero or true
- **THEN** the verifier reports a mismatch and withholds live verification
