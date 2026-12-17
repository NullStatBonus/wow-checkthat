## MODIFIED Requirements

### Requirement: Explicit table mutations in level 9

Level 9 SHALL reject raw writes, metatable changes, insertion, removal, clearing and sorting through the wrapped library functions and their global aliases on frozen tables. It SHALL reject raw writes with secret keys on marked tables and retain the independent snapshot audits.

#### Scenario: Mutable copy of a frozen mixin

- **WHEN** an addon hooks a copied method on a frame
- **THEN** the hook runs on the frame and leaves the frozen mixin unchanged

#### Scenario: Secret key blocked before insertion

- **WHEN** an addon uses rawset with a secret key on a table marked DisallowSecretKeys
- **THEN** the wrapper raises an error without revealing the key or changing the table

#### Scenario: Unordered removal cannot partially change a frozen table

- **WHEN** an addon requests removal of the first element of a frozen array with more than one element
- **THEN** the operation fails before the tail replaces the first element
