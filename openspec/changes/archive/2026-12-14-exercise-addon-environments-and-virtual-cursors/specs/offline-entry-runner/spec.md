## ADDED Requirements

### Requirement: Temporary addon call environment
Level 9 SHALL restore an addon closure's environment after a protected call, preserve all result slots and keep the FrameXML logging flag local.

#### Scenario: The called addon function raises an error
- **WHEN** an addon function fails inside a temporary environment
- **THEN** the call returns false and the error object and restores the original environment

### Requirement: Virtual conduit selection and independent requests
Forever SHALL keep virtual conduits separate from held bag items and record eligible queue, archaeology and kiosk requests without completing them.

#### Scenario: Clear the collection cursor
- **WHEN** the selected conduit has a unique configured virtual ID and the cursor clears
- **THEN** the listener receives the previous virtual ID and the bag item remains in place

#### Scenario: Request a playlist
- **WHEN** an eligible idle lobby fixture receives a valid playlist request
- **THEN** the trace contains the requested playlist and queue membership stays unchanged
