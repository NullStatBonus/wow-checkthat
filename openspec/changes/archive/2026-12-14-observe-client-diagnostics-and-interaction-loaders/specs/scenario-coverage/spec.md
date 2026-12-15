## ADDED Requirements

### Requirement: Inbound diagnostics and interaction loader provenance
Coverage SHALL separate supplied client diagnostics and pings from simulated causes and retain stock ownership of pinned interaction bootstraps.

#### Scenario: Probe receives a forbidden call notice
- **WHEN** the fixture supplies an addon name and forbidden call
- **THEN** the addon listener receives both strings and the observation is excluded from the share without inbound fixtures

#### Scenario: Forever interaction panel unavailable
- **WHEN** a stock interaction bootstrap cannot load its panel
- **THEN** the harness preserves the stock loader result
