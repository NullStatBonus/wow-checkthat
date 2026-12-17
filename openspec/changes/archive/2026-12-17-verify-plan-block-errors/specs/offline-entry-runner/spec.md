## ADDED Requirements

### Requirement: Forced checks for plan blocks
Verification SHALL apply the same forced error and state checks to a level 9 offline plan block as to named addon tests.

#### Scenario: Silent violation before reload
- **WHEN** a verified plan block leaves a frozen table changed, triggers a blocked action or consumes a secure callback error before reload
- **THEN** verification records a failure and LOW confidence without publishing the private callback message
