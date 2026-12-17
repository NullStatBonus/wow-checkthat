## ADDED Requirements

### Requirement: Reusable settings, notifications and encounter rows

The offline runner SHALL preserve client-specific state transitions for supplied settings and alert controls and Forever encounter windows.

#### Scenario: Settings controls release or lose focus

- **WHEN** a loot or speech row is released or a Forever push-to-talk control locks mid-chord
- **THEN** the released row stops receiving changes or the partial chord is discarded, respectively

#### Scenario: Visible notification order changes

- **WHEN** a queued social notification becomes visible
- **THEN** its anchor follows the previous visible alert and container justification

#### Scenario: Forever refreshes an encounter

- **WHEN** an addon retains scroll position and the row count stays the same
- **THEN** existing row objects reflect the updated session and discard obsolete fields
- **AND** the container controls background opacity
