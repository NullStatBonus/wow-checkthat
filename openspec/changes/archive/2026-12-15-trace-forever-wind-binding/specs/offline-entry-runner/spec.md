## ADDED Requirements

### Requirement: Forever wind debug binding requests
With the restricted request trace enabled, level 9 SHALL record the zero-argument wind debug binding call on Forever only. It SHALL leave menu state and permissions unchanged.

#### Scenario: Binding request during combat
- **WHEN** addon code calls C_Debug.ToggleWindDebugMenu without arguments during combat
- **THEN** the enabled Forever trace records the API and combat flag and confidence cannot exceed PARTIAL
- **AND** Era retains its unsupported-call diagnostic
