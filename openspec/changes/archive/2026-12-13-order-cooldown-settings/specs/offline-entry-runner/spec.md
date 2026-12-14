## ADDED Requirements

### Requirement: Forever cooldown option inheritance

The level 9 runner SHALL load shared settings before the cooldown viewer when both are present in the Forever source tree.

#### Scenario: An option loses its new tag

- **WHEN** a tab or category clears its tag after positioning its badge
- **THEN** the stock checker hides the badge
- **AND** the tab uses TOPRIGHT and the category uses LEFT for the anchor
