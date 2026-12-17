## ADDED Requirements

### Requirement: Separate engraving availability from class rune resources
Coverage SHALL defer an unobserved RUNE_UPDATED only on matching evidence that engraving is disabled and keep the raw event gap.

#### Scenario: Disabled engraving with class resource callbacks
- **WHEN** the matching build reports engraving disabled
- **THEN** the engraving callback is deferred and class rune type and power callbacks keep their original status
