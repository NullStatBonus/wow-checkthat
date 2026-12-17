## ADDED Requirements

### Requirement: Main menu controls and error messages

The level 9 runner SHALL expose client-specific menu and bag state and apply the client message filter when a stock error frame receives a message.

#### Scenario: Bag layout uses the registered buttons

- **WHEN** a populated bag bar computes layout with local UI source enabled
- **THEN** it uses the same registered bags as the packaged simulator

#### Scenario: Repeated errors reuse the message

- **WHEN** a throttled error arrives twice with the same text and ID
- **THEN** the second delivery reuses the first font string and any active flash expires on the simulated clock

#### Scenario: Temporary suppression expires

- **WHEN** Forever suppresses messages for one frame
- **THEN** new external errors are hidden until the scheduled reset runs
