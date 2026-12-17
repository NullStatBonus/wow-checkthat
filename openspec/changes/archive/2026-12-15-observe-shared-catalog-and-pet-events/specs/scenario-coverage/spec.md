## ADDED Requirements

### Requirement: Observe Era queue removal
The observer SHALL exercise the existing queue removal API with dungeon finder access disabled.

#### Scenario: Remove the supplied queue
- **WHEN** LeaveSingleLFG removes the supplied Era queue
- **THEN** the observer records LFG_UPDATE and LFG_QUEUE_STATUS_UPDATE
