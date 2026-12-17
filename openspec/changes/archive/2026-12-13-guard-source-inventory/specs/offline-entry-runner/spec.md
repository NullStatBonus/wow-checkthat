## ADDED Requirements

### Requirement: Inventory work and source regression checks
The inventory SHALL exclude confirmed hooks from unresolved work while retaining them in strict coverage gaps. The trusted source comparison SHALL reject individual coverage losses and changed confirmed hooks.

#### Scenario: Empty body without confirmed intent
- **WHEN** a loaded empty function has no confirmed hook classification
- **THEN** the report includes it in unresolved work and counts it separately for review

#### Scenario: A different method improves
- **WHEN** a confirmed hook loses its classification or a modeled method becomes a stub while another method improves
- **THEN** the trusted source comparison fails
