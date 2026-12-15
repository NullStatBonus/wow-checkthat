## ADDED Requirements

### Requirement: Migrate all stored gap readings
The gap importer SHALL preserve each client's original build on the stored readings when migrating a bundle.

#### Scenario: Single-client import
- **WHEN** only Era readings arrive for a legacy bundle containing both clients
- **THEN** existing Forever readings retain their original Forever build as their source
