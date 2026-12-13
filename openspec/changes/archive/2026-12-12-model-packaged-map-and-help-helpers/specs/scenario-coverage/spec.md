## ADDED Requirements

### Requirement: Report empty Lua functions separately

The probe SHALL classify a client source or packaged Blizzard helper whose only instruction returns zero values as defaulted, including inside the UI source error wrapper.

#### Scenario: An extension point is present

- **WHEN** a client declares an empty function for addon hooks
- **THEN** a hook can target it and a direct call receives no substantive credit

#### Scenario: A working table includes verified extension points

- **WHEN** a table has implemented methods and verified empty client extension points
- **THEN** the table can count as modeled while each empty method counts as defaulted
- **AND** any remaining stub or unverified default prevents full table credit

#### Scenario: A one-instruction function returns an argument

- **WHEN** a Lua function returns its input
- **THEN** the probe distinguishes that return from a function with an empty body
