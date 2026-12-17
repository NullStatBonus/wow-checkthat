## ADDED Requirements
### Requirement: Replay installed and missing addon queries
The level 9 verifier SHALL check installed, lowercase and missing addon lookups against both clients' H9 measurements and require those measurements for candidate verification.
#### Scenario: Installed addon
- **WHEN** an addon queries its metadata using a lowercase name
- **THEN** the six results preserve the requested spelling and return the installed title and notes
#### Scenario: Wrong enable state argument order
- **WHEN** the first argument to C_AddOns.GetAddOnEnableState is nil and the second is the addon name
- **THEN** level 9 raises the recorded usage error and earlier levels retain their behavior
