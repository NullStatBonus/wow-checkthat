## Why

The toolkit included six loader fixtures and the full maintainer probe. An addon author needs only the recorder and the widget comparison. PR #996 also exposed gaps in the transition from complete results to a focused run.

## What changes

- Ship one command-driven recorder. Keep the research build and its companions in the checkout (#999).
- Connect the author walkthrough, evidence limits and agent references.
- Preserve usable checks after a completed run and bound error reports during background work (#1000).
- Use the tracked UI filename on case-sensitive hosts (#997).

## Capabilities

### Modified capabilities

- `test-plan-authoring` covers the distributed recorder.
- `slash-interface` covers starting a focused check after completion.
- `run-evidence` covers interruptions in error observation.
- `addon-verification` covers background progress and observation windows.

## Impact

The toolkit, installed skill and plugin share the same recorder. Only the full checkout includes the loader companions. Existing saves and offline import formats remain readable. The player addon stays at the pending 1.5.0 version.
