## ADDED Requirements

### Requirement: Check installed toolkit files
A trusted checkout SHALL support comparing an installed toolkit against its expected files without running the installed code or changing pilot reports.

#### Scenario: Same version with different providers
- **WHEN** installed simulator data or code differs, is absent or contains an extra provider
- **THEN** the comparison fails and names a differing path

#### Scenario: Generated Python bytecode
- **WHEN** the only additional installed files are generated Python bytecode under __pycache__
- **THEN** the installed comparison passes and the ZIP comparison remains strict
