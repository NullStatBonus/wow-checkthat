## ADDED Requirements

### Requirement: Attribute literal hook registrations to client functions
The scanner SHALL count literal hooks on known global, namespace and direct table functions separately from calls. The probe SHALL flag forbidden hook targets as missing.

#### Scenario: Table hook without invocation
- **WHEN** an addon registers a literal method hook on a known global namespace
- **THEN** the hook counts under the qualified name without credit for calling the method

#### Scenario: Local owner
- **WHEN** a local table shadows a client namespace at registration
- **THEN** the scan gives no client hook credit for that table

### Requirement: Count event names from the event registry
The scanner SHALL use the event manifest's events collection for event names.

#### Scenario: Payload type string
- **WHEN** a literal matches only a payload field type
- **THEN** the scanner records no event for that literal
