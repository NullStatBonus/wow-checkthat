## ADDED Requirements

### Requirement: Loaded UI gap reports
Pinned UI setup SHALL report bootstrap file status and rank candidate calls to active stubs and defaults by distinct loaded file count.

#### Scenario: A skipped file contains a call
- **WHEN** only a skipped file contains a call
- **THEN** the file report identifies the skip and the call contributes no rank

#### Scenario: Widget and global names coincide
- **WHEN** a loaded file invokes a widget method using colon syntax
- **THEN** the global of the same name gains no reference from that call
- **AND** the scan changes no coverage classifications
