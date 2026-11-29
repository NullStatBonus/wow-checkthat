## ADDED Requirements

### Requirement: A result command answers in whole sentences
`/ct pass`, `/ct partial`, `/ct fail` and `/ct skip` SHALL print one sentence for the recorded result ("Step passed.", "Step marked partial.", "Step failed.", "Step skipped.", "Step unverified.") and, when the attempt has evidence, one for it ("The checks matched.", "A check did not match.", "Some evidence is missing.", "The step has no required checks."). Each sentence SHALL be its own `L[]` key. A result or evidence value the client does not know SHALL keep its English word.

#### Scenario: Missing evidence
- **WHEN** `/ct pass` records unverified for missing evidence
- **THEN** chat says "Step unverified. Some evidence is missing."

#### Scenario: A check that disagrees
- **WHEN** a pass is contradicted by a check
- **THEN** chat says "Step failed. A check did not match."
