## ADDED Requirements

### Requirement: Full event inventory independent of addon usage
Inventory reports SHALL evaluate the matching client event catalog from the same listener output as the usage report, preserving separate denominators and gate splits.

#### Scenario: No addon uses an observed event
- **WHEN** the fixture receives a catalog event outside scanned usage
- **THEN** the catalog records its triggers and checks its payload without changing the usage report

#### Scenario: Stale event catalog
- **WHEN** client, interface or build differs between the catalog and census
- **THEN** inventory reporting fails before publishing mismatched catalog totals
