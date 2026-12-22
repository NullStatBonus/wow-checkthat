## ADDED Requirements

### Requirement: Deliver ordinary resize handlers
The level 9 harness SHALL deliver OnSizeChanged to ordinary registered handlers on explicit size changes while preserving intrinsic script delivery. Rendered controls SHALL use the resulting dimensions.

#### Scenario: Child follows host
- **WHEN** a handler sets a child to its parent's new width
- **THEN** the child shrinks and an adjacent control can receive input in the new space

#### Scenario: Reapplying the same size
- **WHEN** a handler or caller reapplies the existing dimensions
- **THEN** the operation does not dispatch another resize callback
