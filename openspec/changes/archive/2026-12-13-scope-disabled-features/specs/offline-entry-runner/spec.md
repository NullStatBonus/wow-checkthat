## ADDED Requirements

### Requirement: Build-specific inventory scope

The runner SHALL retain every inventory class and report reviewed disabled workflows separately only with matching client build evidence.

#### Scenario: Disabled feature with shared APIs
- **WHEN** a matching capture returns false for a reviewed feature gate
- **THEN** dedicated workflow entries identify the gate and shared calls remain active

#### Scenario: Uncertain availability
- **WHEN** evidence is missing, conflicting or from another build
- **THEN** affected entries remain active

#### Scenario: Excluded UI addon
- **WHEN** an addon manifest excludes the selected game type
- **THEN** local source loading skips the addon even if an allow list matches
