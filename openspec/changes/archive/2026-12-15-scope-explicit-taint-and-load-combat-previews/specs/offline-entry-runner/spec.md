## ADDED Requirements

### Requirement: Explicit execution taint
Level 9 SHALL propagate explicit forceinsecure calls through nested calls and restore the prior path at secure call and engine callback boundaries.

#### Scenario: A callback forces taint and raises an error
- **WHEN** a secure call runs a callback that forces taint and throws
- **THEN** the registered error handler receives the error and the caller retains its previous execution state

### Requirement: Stock Forever combat previews
The runner SHALL use the pinned Forever inbound formatter for supplied combat preview records without starting protected event processing.

#### Scenario: Supply a cast preview
- **WHEN** a caller provides a filter and a synthetic successful spell cast
- **THEN** the stock bridge returns formatted text and colors without publishing the private processor or outbound namespace
