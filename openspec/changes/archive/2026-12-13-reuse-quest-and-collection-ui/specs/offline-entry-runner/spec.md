## ADDED Requirements

### Requirement: Source-backed timer and outfit state

Level 9 SHALL bind the matching quest timer scripts when supplied and reflect current fixture slots in transmog lookups.

#### Scenario: Timer expiry

- **WHEN** the named frame processes a quest log update with one timed quest and that timer expires
- **THEN** the frame shows the remaining time and hides the expired row on update

#### Scenario: Illusion eligibility changes

- **WHEN** a Forever scenario removes main hand illusion eligibility and then resets the outfit
- **THEN** the lookup loses and regains that slot with either provider
