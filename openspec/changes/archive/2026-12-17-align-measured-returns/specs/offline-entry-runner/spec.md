## ADDED Requirements

### Requirement: Preserve observed result counts for absent data
The level 9 runner SHALL distinguish a measured absence of results from a single nil or an empty collection for supported queries. Exact negative samples SHALL NOT override configured atlas data.

#### Scenario: No map group
- **WHEN** an addon asks for the group of a map without a group
- **THEN** the query returns zero results

#### Scenario: A fixture supplies an atlas absent from the recording
- **WHEN** an addon reads an atlas configured by the test under a name that previously returned no results
- **THEN** the query returns the configured atlas

#### Scenario: An empty totem slot contains an interior nil
- **WHEN** an addon queries an empty first totem slot on either client
- **THEN** it receives seven results with a nil icon and two trailing zeroes
