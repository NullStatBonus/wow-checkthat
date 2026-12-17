## Context
A release claim depends on the correct saved revision and the last attempt (#520, #567).

## Goals
Identify misplaced evidence locally and withhold verification without revealing file paths in the verification report.

## Decisions
Compare stored run IDs using the same filename conversion as the collector. Reuse unreadable revision handling. Check explicit claim and evidence markers before crediting a pass. Keep legacy omissions readable.

## Risks
Manual file organization can break identity checks. Collect original exports again into a clean destination.

## Non-Goals
These checks cannot authenticate the origin of a locally edited record. Tooling does not change tag publication (#567).
