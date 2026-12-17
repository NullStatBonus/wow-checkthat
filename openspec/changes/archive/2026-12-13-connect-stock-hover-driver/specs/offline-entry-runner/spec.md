## ADDED Requirements

### Requirement: Stock hover driver

Level 9 SHALL preserve scalar positions in scrubbed results and route frame auto-hide registrations to the available Blizzard hover driver.

#### Scenario: Non-scalar and secret arguments
- **WHEN** a caller scrubs mixed arguments
- **THEN** public booleans, numbers and strings keep their positions and every other position returns nil

#### Scenario: Child hover and timeout
- **WHEN** frame updates run and the pointer leaves the registered parent and child bounds past the configured delay
- **THEN** the stock driver hides the parent and marks it statehidden

#### Scenario: Cancelled registration
- **WHEN** a handle unregisters a pending auto-hide
- **THEN** the outstanding timeout cannot hide the frame
