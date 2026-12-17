## MODIFIED Requirements

### Requirement: Gap manifest
`tools/ctprobe/gaps.json` SHALL list every fact the fake client or `docs/contracts.md` treats as chosen, guessed or unmeasured, with an id, a category (A, B, C, D, R or X), its clients, and a source or, for R and X, a reason. R SHALL identify an issue and have no reader or session step. A B or C gap SHALL name its session step. The tests SHALL fail when a line or fake-client comment says a fact is chosen, guessed or unmeasured and names no gap.

#### Scenario: A new guess without a gap
- **WHEN** a contributor writes "the default is chosen" in `docs/contracts.md` with no `(gap <id>)`
- **THEN** `tools/test_ctprobe_gaps.py` fails and names the line

#### Scenario: An A gap with no reader
- **WHEN** the manifest has an A gap for Era with a probe source and no reader writes it
- **THEN** the dry run in `tests/test_ctprobe_gaps.lua` fails and names the gap

#### Scenario: Targeted evidence is missing
- **WHEN** an R entry describes a pending observation
- **THEN** the automatic collection list and completion totals remain unchanged

### Requirement: Gap importer
`ct.py gaps --src <CTProbe.lua>` SHALL accept only matching A, B and C keys, drop private fields except game text names in S3 and U12, mask IDs and merge without deleting earlier readings. It SHALL unpack C1 rows, C2 chunks and W13 frames before validation and count W13 only when complete. Format 2 SHALL store each new reading’s build, retain format 1 bundle attribution and exclude stale readings from current readiness.

#### Scenario: A stray key
- **WHEN** the saved variables hold a gap id the manifest does not list
- **THEN** `ct.py gaps` exits with an error that names the id

#### Scenario: Talent names are game text
- **WHEN** an S3 reading holds talent names and an I7 reading holds a bank tab name
- **THEN** the merged S3 reading keeps the talent names and the I7 reading has no name

#### Scenario: Merge readings from multiple builds
- **WHEN** a newer build contains a partial set of readings
- **THEN** older measurements remain available with their original attribution and cannot establish current build alignment
