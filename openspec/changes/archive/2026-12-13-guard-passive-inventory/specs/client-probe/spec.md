## ADDED Requirements

### Requirement: Passive inventory dispatch guard

The development inventory SHALL limit dispatch to its reviewed catalog and retain the query name and index in the caller while each query executes.

#### Scenario: Extra call

- **WHEN** the inventory attempts a call outside either completed reference catalog
- **THEN** the offline dispatch check fails even if the result would be discarded

#### Scenario: Diagnostic context

- **WHEN** a native query is invoked
- **THEN** the Lua caller has the current query name and one-based index available for diagnostics
