# drive-live-scenes Specification

## Purpose

Let a local browser control a paused offline test and return to its Lua assertions.

## Requirements

### Requirement: Drive paused tests locally

The toolkit SHALL support this workflow only on request. Accept only scoped actions from an authenticated local session and resume the original Lua assertions.

#### Scenario: Drive paused tests locally

- **WHEN** the operator clicks a visible control and resumes
- **THEN** the running test observes the updated state in Lua

#### Scenario: Ordinary runs

- **WHEN** a test runs without visual options
- **THEN** no browser, asset resolution or capture is required
