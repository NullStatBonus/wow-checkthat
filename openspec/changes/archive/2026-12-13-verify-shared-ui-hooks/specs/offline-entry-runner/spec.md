## ADDED Requirements

### Requirement: Shared control callback hooks
The runner SHALL preserve confirmed empty control hooks across packaged and source-enabled runs and report direct hook calls as defaults.

#### Scenario: A unit menu inherits an empty click method
- **WHEN** the captured checkbox entry shares the base click function in the matching UI tree
- **THEN** calling the inherited hook returns no values and records the child path as defaulted

#### Scenario: A child implements a method
- **WHEN** a scroll view defines its own drag behavior
- **THEN** the base drag hook classification does not replace the override
