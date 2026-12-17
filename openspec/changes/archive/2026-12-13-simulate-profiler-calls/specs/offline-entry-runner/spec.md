## ADDED Requirements

### Requirement: Level 9 profiler calls

The harness SHALL execute measured callbacks with supplied arguments and return a result before all callback returns, including nils.

#### Scenario: Nested markers

- **WHEN** an inner measured callback records an event
- **THEN** each active measurement receives a separate snapshot relative to its own start with ticks at the reported frequency

#### Scenario: Callback failure

- **WHEN** a measured callback raises an error
- **THEN** the harness removes the failed measurement and propagates the error without ending the enclosing measurement

#### Scenario: Blizzard benchmark

- **WHEN** the stock benchmark runs a derived iteration callback
- **THEN** each iteration executes once and its measurement is available to the benchmark
