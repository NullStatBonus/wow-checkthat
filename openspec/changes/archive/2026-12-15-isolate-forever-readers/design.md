## Decisions
Bind callbacks to the batch, character and build. Let stopped readers drain. Require reload after timeout. Keep companion reloads explicit. Compare current tree records by ID and check historical matches separately.

## Non-Goals
Broad native scans remain outside this refresh (#844). Live calibration and unreviewed readers remain tracked in #900. No new game behavior is inferred from offline tests.
