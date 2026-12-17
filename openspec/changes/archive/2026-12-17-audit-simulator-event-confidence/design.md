## Decisions

Check arguments at the shared dispatch point. Use the same arity rule as explicit injections. Only callbacks attributed to the addon record the assumption.

## Non-Goals

The change does not settle native nil behavior (#875).
