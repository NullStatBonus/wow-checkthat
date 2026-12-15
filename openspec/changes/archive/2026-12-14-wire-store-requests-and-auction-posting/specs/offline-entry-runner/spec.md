## ADDED Requirements

### Requirement: Offline store requests and auction posting
Level 9 SHALL use available stock store request wrappers and track Era auction posting against a selected bag item.

#### Scenario: Store visibility
- **WHEN** the pinned inbound wrapper shows a store frame and escape closes it
- **THEN** the visibility query follows the private frame without a purchase

#### Scenario: Cancel a partial posting
- **WHEN** an Era addon cancels after one queued stack posts
- **THEN** only the completed stack consumes items and deposit money

#### Scenario: Center the camera
- **WHEN** an addon invokes CenterCamera
- **THEN** simulated yaw and pitch reset while zoom and the view slot remain unchanged
