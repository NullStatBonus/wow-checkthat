## ADDED Requirements

### Requirement: Market, choice, graphics and navigation fixtures

Level 9 SHALL scope market and choice requests to simulated state, preserve recorded atlas data and isolate local UI imports.

#### Scenario: An import is retained by another addon
- **WHEN** a second addon calls a saved importer with its own module of the same name
- **THEN** the importer still resolves the first addon's export

#### Scenario: A local export failed
- **WHEN** a source file failed to load
- **THEN** its failed result cannot be imported as a module

#### Scenario: Atlas size conflict
- **WHEN** a fixture and a recording describe different dimensions for the same atlas
- **THEN** the recorded dimensions take precedence

#### Scenario: Quest response
- **WHEN** a quest choice query slot differs from its response ID
- **THEN** the response uses the ID
