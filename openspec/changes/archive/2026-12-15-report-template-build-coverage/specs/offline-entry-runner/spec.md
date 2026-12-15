## ADDED Requirements

### Requirement: Separate bundled measurement inventory from addon usage
Verification SHALL report per-client template counts by source build status and API counts by completeness of current templates. The candidate gate SHALL verify those counts against the checkout separately from addon calls.

#### Scenario: One API has current and older answers
- **WHEN** only one of two recorded templates matches the census build
- **THEN** the API counts once under someCurrent and each template counts under its own status

#### Scenario: The pilot inventory is substituted
- **WHEN** a report supplies different counts or an unexpected inventory field
- **THEN** the candidate gate withholds the verified claim
