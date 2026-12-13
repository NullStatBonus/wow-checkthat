## Context

CI exercised the checkout, while the release workflow ran the staged copy. The existing archive smoke test validated a plan without replaying both clients.

## Goals / Non-Goals

Exercise the actual ZIP in isolation and retain reproducible offline evidence. Live calibration and player checks remain separate under #494 and #496.

## Decisions

Use one trusted local build artifact. Reject ambiguous inputs. Extract to a temporary directory and ignore Python environment overrides. Run the bundled verifier and require fresh passing client results, a valid import checksum and matching report and guide digests. Upload only the report, guide and import. Preserve the existing independent tag release policy for the game addon.

## Risks / Trade-offs

A malformed archive can contain executable code. Only run the helper on the checkout's own build. Each workflow replaces its previous RowCheck invocation to avoid duplicate simulator costs.
