## ADDED Requirements

### Requirement: Separate addon interaction evidence

The inventory SHALL report directly invoked table methods and optional hook candidates as separate static evidence without changing the weighted coverage result.

#### Scenario: Guarded method and hook

- **WHEN** an addon invokes a censused table function and passes a literal name list through a hook helper
- **THEN** the inventory identifies the table call and hook candidates separately without treating a hook as a call

### Requirement: Explicit table mutations in level 9

Level 9 SHALL reject raw writes, metatable changes, insertion, removal and sorting through the wrapped library functions on frozen tables. It SHALL reject raw writes with secret keys on marked tables and retain the independent snapshot audits.

#### Scenario: Mutable copy of a frozen mixin

- **WHEN** an addon hooks a copied method on a frame
- **THEN** the hook runs on the frame and leaves the frozen mixin unchanged

#### Scenario: Secret key blocked before insertion

- **WHEN** an addon uses rawset with a secret key on a table marked DisallowSecretKeys
- **THEN** the wrapper raises an error without revealing the key or changing the table

### Requirement: Keep interaction checks distinct from native effects

The harness SHALL distinguish a legacy auction hook from a completed post and SHALL expose zero-result widget methods on the censused receivers.

#### Scenario: Legacy auction notification

- **WHEN** an Era test invokes the guarded StartAuction hook path
- **THEN** listeners see the arguments and no auction or deposit is created

#### Scenario: Widget methods on an unrelated receiver

- **WHEN** a plain Frame looks up AdvanceTime, ResetInputMode, TakeActor or ZeroCachedCenterXY
- **THEN** the frame does not expose the method

### Requirement: Standalone timer isolation

A standalone clock SHALL run timer callbacks through the same execution path guard as a full client.

#### Scenario: A timer changes taint and fails

- **WHEN** a standalone timer changes its execution state and raises an error
- **THEN** the clock reports the error and restores its caller's prior execution state
