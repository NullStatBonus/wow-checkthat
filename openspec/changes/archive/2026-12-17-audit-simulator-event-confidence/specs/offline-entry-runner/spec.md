## ADDED Requirements

### Requirement: Simulator listener argument evidence
Level 9 SHALL apply the same catalog type checks to simulator callbacks and injected events. It SHALL report unsupported simulator argument counts in chosenDefaults for addon listeners.

#### Scenario: Initial soft interaction
- **WHEN** the addon accepts a simulated target acquisition with nil for a required previous GUID
- **THEN** a matching simulator sequence receives delivery credit and the client and scenario reports flag the event payload

#### Scenario: Missing simulator field
- **WHEN** a simulator callback omits the required bag index and the addon ignores the index
- **THEN** the callback runs and chosenDefaults includes eventPayloads.BAG_UPDATE
