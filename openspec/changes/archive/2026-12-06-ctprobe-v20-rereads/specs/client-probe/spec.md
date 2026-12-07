## MODIFIED Requirements

### Requirement: Gap importer
`ct.py gaps --src <CTProbe.lua>` SHALL reject a key that is not an A, B or C gap of that client in the manifest. It SHALL drop private field names, except a `name` with a text value in the gaps whose names are game text (S3 and U12). It SHALL mask ids and merge the readings into `tools/clients/measured-gaps.json` without removing readings an earlier run saved.

#### Scenario: A stray key
- **WHEN** the saved variables hold a gap id the manifest does not list
- **THEN** `ct.py gaps` exits with an error that names the id

#### Scenario: Talent names are game text
- **WHEN** an S3 reading holds talent names and an I7 reading holds a bank tab name
- **THEN** the merged S3 reading keeps the talent names and the I7 reading has no name
