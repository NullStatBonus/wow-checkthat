## ADDED Requirements

### Requirement: Temporary addon scope switching
For a directly calling addon closure under pcallwithenv, level 9 SHALL report the current scope, test global identity and allow a switch to the addon globals.

#### Scenario: Reentrant scoped call
- **WHEN** the same function switches to globals in a nested invocation
- **THEN** the outer invocation resumes with its own scope and the original environment is restored at exit

#### Scenario: Stock source exclusion
- **WHEN** the scoped call targets a function from a Blizzard addon path
- **THEN** the runner leaves the function and its environment unchanged
