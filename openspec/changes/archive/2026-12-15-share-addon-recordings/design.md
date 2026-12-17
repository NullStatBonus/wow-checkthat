## Decisions

Write one temporary snapshot per requested client before launching workers. Leave row provenance intact. Keep the harness build filter for bundled data and strict build checks for explicitly requested files. Fall back to the original file if projection fails. Remove projections when workers finish.

## Non-Goals

No cross-run cache or change to how measurements count toward confidence.
