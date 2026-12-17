## ADDED Requirements

### Requirement: Detect stale edit box searches

The paired suite SHALL check delayed search results and Enter submission for Era and Forever using separate defects.

#### Scenario: Earlier search finishes last

- **WHEN** a second character extends a query and the first search returns last
- **THEN** the clean control keeps the newer result and the unguarded callback fails the latest result check

#### Scenario: Enter while a search is pending

- **WHEN** the user extends a query and submits before the new result arrives
- **THEN** the clean control submits the current text and releases focus
- **AND** submitting the previous result fails the submitted query check
