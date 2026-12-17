## Context

One saved file can contain multiple builds. A later import can retain richer answers from an earlier file.

## Goals / Non-Goals

Keep old answers usable. Require a known matching build for each measured answer used in live verification. This does not certify other simulator models.

## Decisions

Keep the selected row's build alongside its arity and values. Accept numeric dotted builds. Count source status independently of argument matching. Use the simulator census as reference. Load legacy rows without inventing a source. For the initial migration, match each existing row to the sanitized probe by client, API, argument template, return count and complete value. Leave differences unattributed to avoid publishing changes in player state.

## Risks / Trade-offs

Repeated build strings enlarge the file. Keeping metadata on the selected row prevents a second index from drifting. A full gate can fail until the relevant API is measured again.
