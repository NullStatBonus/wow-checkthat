## ADDED Requirements

### Requirement: Declared secure hook restrictions
Level 9 SHALL reject hooks on original client functions with a matching build declaration of SecureHooksAllowed=false. The coverage probe SHALL exclude these targets from successful hook coverage.

#### Scenario: Hooking a prohibited function
- **WHEN** addon code attempts to hook a prohibited global or namespace function
- **THEN** the call raises an error and the original function remains installed

#### Scenario: An unrelated method shares a name
- **WHEN** an addon hooks its own method with the same name
- **THEN** the hook runs after the original method and preserves its results

#### Scenario: Missing or stale permission data
- **WHEN** a function manifest lacks hook restrictions or names another build
- **THEN** its declarations do not block hooks
