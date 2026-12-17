## ADDED Requirements

### Requirement: Report simulator event observations independently

The coverage tool SHALL identify callbacks received by a fixture addon from simulator actions without directly injecting event names. The report SHALL retain the independent static event inventory and exclude observations from the API score.

#### Scenario: Repeated callbacks
- **WHEN** inventory setup and a bag transfer both reach the addon with BAG_UPDATE
- **THEN** both triggers appear and the event contributes its family weight only once

#### Scenario: No observed delivery
- **WHEN** a used event does not reach the listener in these scenarios
- **THEN** the report lists the name as unobserved without inferring its live behavior
