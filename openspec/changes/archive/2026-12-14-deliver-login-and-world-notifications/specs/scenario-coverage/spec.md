## ADDED Requirements

### Requirement: Observe client readiness and world changes
The event observer SHALL exercise login, rendering, trainer and companion updates on both clients and Forever navigation, scenario, survey and journal changes.

#### Scenario: Navigation arrival
- **WHEN** a Forever fixture reports arrival at a waypoint
- **THEN** the observer records the destination signal and its argument count
