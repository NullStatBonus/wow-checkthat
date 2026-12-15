## ADDED Requirements

### Requirement: Separate verified startup placeholders from unfinished work
The inventory SHALL report a verified replacement separately in gapWork without changing the startup provider, its defaulted class or its fidelity score.

#### Scenario: Empty startup save and functional loaded editor
- **WHEN** the startup save neither loads the editor nor edits the macro and the loaded save persists the expected edit exactly once
- **THEN** the work report counts the empty startup provider under verifiedAfterLoad and retains its dispatch evidence

#### Scenario: Premature edit
- **WHEN** the startup save edits the macro before the editor loads
- **THEN** the probe fails and awards no post-load verification
