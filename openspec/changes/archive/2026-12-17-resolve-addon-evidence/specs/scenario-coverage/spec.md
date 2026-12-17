## ADDED Requirements

### Requirement: Report bounded inferred workflows
The simulator SHALL distinguish an exercised inference from a client observation and a mock. It SHALL preserve the ordinary fallback when an optional assumption is absent. An inferred result SHALL limit confidence and remain traceable.

#### Scenario: Indexed result with an unknown layout
- **WHEN** an addon reads a supplied result in a matching context
- **THEN** it reads the selected values with their supplied arity and nil positions and cannot mutate the stored result

#### Scenario: An unavailable listener
- **WHEN** a test selects a build-specific unavailable registration and the addon attempts that registration
- **THEN** the new listener cannot receive the event and the result is conditional, without changing unrelated subscriptions

#### Scenario: No cross-client inference
- **WHEN** a test supplies client-specific data
- **THEN** it does not install a method absent from that client or enable a disabled service
