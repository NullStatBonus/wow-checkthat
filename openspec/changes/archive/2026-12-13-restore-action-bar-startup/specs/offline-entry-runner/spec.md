## ADDED Requirements

### Requirement: Optional action bar startup
Level 9 SHALL start the seven optional action bars hidden at their XML dimensions and check layout initialization independently of visibility.

#### Scenario: A bar appears before layout selection
- **WHEN** an optional bar is shown before it has system information
- **THEN** it remains uninitialized and managed positioning can run without a selected layout
