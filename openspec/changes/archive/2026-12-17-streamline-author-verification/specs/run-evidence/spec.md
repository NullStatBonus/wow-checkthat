## MODIFIED Requirements

### Requirement: Passive client error observation
When the client provides the error frame display method and secure hooks, CheckThat SHALL observe errors without replacing the global handler.
#### Scenario: Resume and reopen
- **WHEN** a run resumes and another starts
- **THEN** the same observer records one line per error during runs and ignores warnings, locals and idle calls
#### Scenario: Observer unavailable
- **WHEN** registration fails or the observed handler changes
- **THEN** silence cannot establish a clean result without another error source
#### Scenario: Interrupted capture during a filtered check
- **WHEN** repeated background checks sample the same loss of coverage
- **THEN** the step keeps one notice and a filter excluding that notice cannot establish absence during the interruption
