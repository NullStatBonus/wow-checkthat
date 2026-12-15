## ADDED Requirements

### Requirement: Trace silence requests for known members
Level 9 SHALL record ordered channel and party silence requests on both clients for known fixture members without changing roster flags.

#### Scenario: A local index differs from the display index
- **WHEN** a channel silence call identifies a known roster member by local channel index
- **THEN** the trace records the corresponding channel name and supplied boolean flag

#### Scenario: Address a member of another roster
- **WHEN** a party request specifies a member who appears only in a channel roster
- **THEN** the request stays unresolved and the trace remains unchanged
