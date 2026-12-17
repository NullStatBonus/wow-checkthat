## ADDED Requirements

### Requirement: Delayed row updates and report bursts
The seeded suite SHALL detect stale delayed writes to recycled rows and duplicate reports for a single pending update on both clients.

#### Scenario: Rebound icon
- **WHEN** an earlier icon callback replaces the icon of a newly bound row
- **THEN** the detector requires the late row icon check to fail with the old file ID

#### Scenario: Hidden event burst
- **WHEN** two bag updates schedule two reports for one pending update
- **THEN** the detector requires the single burst report check to observe two reports instead of one
