## ADDED Requirements

### Requirement: Grouped extension declarations

The source loader SHALL recognize explicitly declared groups of empty extension methods only within a contiguous sequence on the same owner.

#### Scenario: A child implements one callback

- **WHEN** a child overrides a grouped empty callback and inherits another
- **THEN** the inherited empty callback remains a confirmed hook and the implemented callback keeps its behavior

#### Scenario: The declaration ends

- **WHEN** a method with an implementation or a new owner interrupts a group
- **THEN** the declaration gives no hook status to subsequent empty methods
