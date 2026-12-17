## ADDED Requirements

### Requirement: Replay bare widget metrics on both clients

Level 9 SHALL replay W23 pushed text offsets and distinguish the fresh font height from the line height of a Lua font string.

#### Scenario: Offset override
- **WHEN** XML sets a pushed text offset and a later call sets a new pair
- **THEN** the button returns the XML values first and the new pair after the call

#### Scenario: Unstyled text
- **WHEN** a Lua font string has no font yet
- **THEN** its font path is nil and its line height is zero

### Requirement: Isolate quick widget observations

The optional CTProbe quick check SHALL preserve the first successful numeric result per build separately from W23.

#### Scenario: Bad cursor reading
- **WHEN** the cursor returns nonnumeric data
- **THEN** the probe hides the temporary widgets and saves no sample for that attempt
