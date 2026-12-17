## ADDED Requirements

### Requirement: Inventory the full client census

The coverage tool SHALL optionally list the selected census build, callable name, implementation class and source for each global function, namespace function, distinct widget method and table function path. It SHALL count table methods independently and preserve the usage score.

#### Scenario: A function has no addon users
- **WHEN** the census contains a global that no scanned addon family calls
- **THEN** the inventory includes its implementation with zero users

#### Scenario: A numeric key holds a table
- **WHEN** a nested table has a method under a numeric key
- **THEN** the inventory checks the callable at the numeric key and leaves unknown method usage blank
