## ADDED Requirements

### Requirement: Identify the failed scenario assertion
Scenario reports SHALL identify the required assertion whose diagnostic stopped the test when the runner can attribute it. Public scenario results SHALL omit raw assertion errors and undeclared labels.

#### Scenario: A nested comparison fails before a later check
- **WHEN** a required named table comparison fails before the final check
- **THEN** the scenario identifies the comparison label even though both checks are missing

#### Scenario: A caught failure precedes another error
- **WHEN** a hook catches an assertion and exits with a different error
- **THEN** the scenario does not attribute the failure to the caught assertion
