## ADDED Requirements

### Requirement: Report delivered argument counts
The coverage report SHALL compare every observed callback for a used event with the documented argument range for its client. It SHALL keep receipt independent of this comparison.

#### Scenario: A callback varies across invocations
- **WHEN** one invocation falls outside the range and another fits
- **THEN** the report records the mismatch with its action and received count and preserves the observed event

#### Scenario: No documented range
- **WHEN** the listener receives a used name without an argument range
- **THEN** the report lists the name as unchecked
