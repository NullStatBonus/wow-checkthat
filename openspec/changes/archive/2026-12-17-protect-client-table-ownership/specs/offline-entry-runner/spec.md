## ADDED Requirements

### Requirement: Client table ownership at freeze
Level 9 SHALL reject freezing the client global environment, shared Lua libraries, API namespaces, Enum, Constants and their direct groups through addon calls. It SHALL use object identity to distinguish addon replacements.

#### Scenario: An addon attempts to freeze the global environment
- **WHEN** the addon catches the failed freeze attempt and reloads
- **THEN** the global environment remains mutable and the next test runs with its normal hidden globals

#### Scenario: Namespace replacement
- **WHEN** addon code holds the original client namespace and replaces the global with an addon table
- **THEN** a freeze attempt on the original fails and the addon can freeze its own table
