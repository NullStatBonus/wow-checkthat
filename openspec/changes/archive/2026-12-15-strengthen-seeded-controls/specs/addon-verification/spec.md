## ADDED Requirements

### Requirement: Enforce independent offline checks
Addon verification SHALL require every seeded case on both clients and fail when a named test sends an error to the default handler.

#### Scenario: Named test opts out of strict mode
- **WHEN** a test sets failOnError to false and a handled error occurs
- **THEN** verify-addon fails and ordinary strict test runs honor the opt-out

#### Scenario: Counts hide an omitted case
- **WHEN** all counts agree but a required defect is absent from the case verdicts
- **THEN** offline verification fails
