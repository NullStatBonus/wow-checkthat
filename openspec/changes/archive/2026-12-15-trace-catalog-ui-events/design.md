## Context
A UI registration can belong to an inactive branch.

## Goals
Identify consumers and test delivery independently.

## Decisions
Reuse the pinned source scan and separate XML references. Drive the existing listener through fixture transitions. Require explicit pending club streams because reads can initialize an empty list.

## Risks
Virtual templates can be unused. Source references earn no delivery credit.

## Non-Goals
Live timing calibration remains in #494 and further catalog review in #877.
