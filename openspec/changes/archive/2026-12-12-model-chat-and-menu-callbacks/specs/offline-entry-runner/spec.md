## ADDED Requirements

### Requirement: Auction messages and menu callbacks
The level 9 simulator SHALL format auction notices with client strings and preserve callback order and owner checks for menu tooltips.

#### Scenario: Another owner takes the tooltip
- **WHEN** a callback transfers ownership and the former owner requests a hide through HideTooltipEx
- **THEN** the tooltip remains visible

#### Scenario: Localized auction sale
- **WHEN** an addon formats a sold notice with an item link
- **THEN** the current client format string receives the link unchanged

### Requirement: Tooltip cleanup and reuse
The level 9 simulator SHALL release inserted frames and money rows before addon clear hooks and clear client-specific comparison and bar state on hide.

#### Scenario: Money frame reuse
- **WHEN** a tooltip clears two rows and then displays money again
- **THEN** the first named row is reused and the second stays hidden

#### Scenario: Inserted frames
- **WHEN** a tooltip clears its inserted frames
- **THEN** both clients hide them and Era also detaches them
