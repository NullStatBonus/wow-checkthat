## Decisions

Use stock handlers to distinguish nameplate tokens from numeric enums. Check the outer type of objects, allow either spell identifier type and preserve optional nils. Report required missing GUIDs as assumptions when injected.

## Non-Goals

Native nil GUID confirmation remains open in #875. This change does not check object identity or model new events.
