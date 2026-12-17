## ADDED Requirements

### Requirement: Distinguish reproduced stock scene errors from missing harness behavior
Level 9 SHALL preserve direct stock reset and rotate button load errors. The inventory SHALL keep matched failures defaulted and identify them separately from unresolved dependencies.

#### Scenario: Stock failure reproduced
- **WHEN** a pinned button load fails on the absent base OnLoad and the isolated client file gives the same error
- **THEN** the work report counts a verified stock error without awarding behavior credit

#### Scenario: Packaged fallback
- **WHEN** the installed method lacks its dependency and no matching stock provider ran
- **THEN** the missing dependency remains unresolved

#### Scenario: Normal template creation
- **WHEN** an addon creates the scene control frame from its template
- **THEN** the parent initializes the buttons without invoking the two unbound child load methods
