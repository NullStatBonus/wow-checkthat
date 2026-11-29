## ADDED Requirements

### Requirement: The tools warn about an old integration stamp
`ct validate` and `ct doctor --tools` SHALL warn when the `CheckThat integration:` stamp of the addon's `AGENTS.md` or `CLAUDE.md` has a number below the toolkit's contract. The warning SHALL name each number that is behind and the contract URL, and SHALL NOT change an exit code. The toolkit's numbers SHALL live in one table that the contract test checks.

#### Scenario: Old stamp
- **WHEN** `ct validate` runs on a valid plan in a repository whose `AGENTS.md` says `plan 2` and the toolkit's plan revision is higher
- **THEN** it prints a warning that names `plan 2` and the contract URL, and exits 0

#### Scenario: Where it looks
- **WHEN** the command runs in a subfolder
- **THEN** it reads `AGENTS.md`, then `CLAUDE.md`, in each folder up to the first one that holds `.git`, and uses the first stamp it finds

#### Scenario: No stamp or a current one
- **WHEN** the repository has no stamp line, or every number is at least the toolkit's
- **THEN** no stamp warning is printed
