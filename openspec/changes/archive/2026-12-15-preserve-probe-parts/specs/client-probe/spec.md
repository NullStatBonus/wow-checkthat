## ADDED Requirements

### Requirement: Publish complete measurement parts
CTProbe SHALL preserve saved values, shapes and build metadata until the corresponding part completes.

#### Scenario: Interrupted measurement
- **WHEN** the UI reloads during a values or shapes part
- **THEN** no queued function from that part appears newly complete

#### Scenario: Completion
- **WHEN** a merge part finishes
- **THEN** the next stage sees all results of that part and earlier unrelated results
