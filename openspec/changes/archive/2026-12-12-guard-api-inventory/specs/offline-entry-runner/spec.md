## ADDED Requirements

### Requirement: Standalone API coverage regression check
Pull request CI SHALL compare both standalone client inventories to the base revision by category and name.
The check SHALL fail for an absent result, unclassified current answer, removed API or rank loss.
Ranks descend from modeled or measured to defaulted, stub and missing.

#### Scenario: Equal totals conceal a loss
- **WHEN** one method becomes modeled and a different model becomes a stub
- **THEN** the check fails and identifies the lost model

#### Scenario: Non-callable global
- **WHEN** a table replaces a global function
- **THEN** the function is classified as missing
