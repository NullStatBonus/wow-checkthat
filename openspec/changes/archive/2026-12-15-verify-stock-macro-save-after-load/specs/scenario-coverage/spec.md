## ADDED Requirements

### Requirement: Verify stock editor dispatch separately from startup
The UI source report SHALL keep the startup provider and report verified load-on-demand behavior separately.

#### Scenario: Era editor replaces its placeholder
- **WHEN** the pinned editor replaces MacroFrame_SaveMacro and dispatches the changed text once to EditMacro
- **THEN** the Era gap report and requested helper output identify that dispatch while preserving the empty startup provider

#### Scenario: A load succeeds without a verified replacement
- **WHEN** the targeted probe fails or omits the expected dispatch evidence
- **THEN** verification fails without assigning post-load credit
