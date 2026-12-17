## ADDED Requirements

### Requirement: Reject invalid frame observations before writing
The W13 importer SHALL reject a complete scan with conflicting or missing parent outcomes or an inconsistent declared count before replacement. Generation SHALL validate each current parent observation, including partial rows, before writing the parent maps. The documented Forever 71346 count exception remains valid.

#### Scenario: A partial observation supplies incompatible parent states
- **WHEN** a partial observation identifies a frame as both a root and a child
- **THEN** generation fails and preserves the existing output
