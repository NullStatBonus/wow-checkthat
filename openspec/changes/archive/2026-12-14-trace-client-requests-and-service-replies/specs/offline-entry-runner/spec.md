## ADDED Requirements

### Requirement: Opaque URL and macro calls
Level 9 SHALL record URL and macro requests without launching destinations or executing text.

#### Scenario: Session changes
- **WHEN** a test resets its character or reloads after making requests
- **THEN** both request traces are empty

### Requirement: Client service response boundaries
Level 9 SHALL use explicit position rows on both clients, Era roster requests and Forever garden, forge, season and scrapping state.

#### Scenario: Pending scrap changes
- **WHEN** a Forever test removes pending items in bulk
- **THEN** the observer sees a single pending change after the removal and the items remain in inventory
