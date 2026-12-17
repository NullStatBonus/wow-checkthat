## ADDED Requirements

### Requirement: Attribute indirect execution of unresolved calls

Level 9 SHALL retain the addon origin of calls through secure execution, frame handlers and their hooks. The optional trace SHALL retain the timer callback origin through a tail call and distinguish a direct native timer registration from an addon callback definition.

#### Scenario: Secure calls from tests and addons
- **WHEN** setup and an addon independently invoke an unsupported game API through secure execution
- **THEN** only the addon call limits addon confidence and each trace identifies its caller

#### Scenario: Shared native frame script
- **WHEN** test code and an addon register the same game function as a script or hook on separate slots
- **THEN** the trace reports the owner of the executed registration and preserves GetScript identity

#### Scenario: Timer callbacks
- **WHEN** timers are cancelled or two callers schedule the same native function
- **THEN** the trace reports only executed entries and keeps separate callers without inventing a native definition line

### Requirement: Report fixture calls in gap traces

The trace SHALL distinguish matched mock answers, unmatched mock calls and actual provider calls to the same name on one client. It SHALL omit argument and return values.

#### Scenario: Only a mock ran
- **WHEN** a tracked call uses an author fixture
- **THEN** the trace records the match result and keeps the provider in the missed list until a qualifying execution

### Requirement: Track actual registry deliveries

Level 9 SHALL attribute a delivered event to executed addon callbacks behind the frame event registry, including callbacks with bound arguments.

#### Scenario: Unverified registry payload
- **WHEN** a test injects an event without a documented contract and the registered addon callback handles it
- **THEN** the event limits confidence and an enabled trace identifies the addon callback

#### Scenario: Local registry notification
- **WHEN** code calls TriggerEvent directly
- **THEN** the registry still runs its callbacks without earning game event credit

### Requirement: Show role checks for scoped finder queries

The public level 9 GetLFGMode SHALL expose a role check by category and, for a specified raid finder slot, by matching ID. It SHALL use the pinned mode implementation when available, preserving the established explicit queue overrides.

#### Scenario: Role check between queue states
- **WHEN** a role check overlaps a queue fixture for the same category
- **THEN** a matching proposal or active queue takes precedence, and the role check precedes suspended or listed status
