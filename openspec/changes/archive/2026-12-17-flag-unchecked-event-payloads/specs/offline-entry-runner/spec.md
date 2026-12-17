## ADDED Requirements

### Requirement: Injected event payload confidence
Level 9 SHALL report an assumed payload in chosenDefaults when the addon receives an injected event with registration-only evidence or a conflicting known Lua field type.

#### Scenario: Explicit injection with an undocumented payload
- **WHEN** an addon handles a required injected event successfully on a client with only registration evidence
- **THEN** the listener may earn delivery credit while confidence is at most PARTIAL

#### Scenario: Test-only listener
- **WHEN** only test code receives the injected event
- **THEN** the injection does not reduce addon confidence
