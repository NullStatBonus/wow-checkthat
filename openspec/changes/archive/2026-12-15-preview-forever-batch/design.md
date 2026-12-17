## Decisions

Use the verifier's required set and input checks. Split current observations into temporary files once. Record a comparison only after the Lua case and its cleanup have finished. Keep failures across repeated uses. Retry eligible static comparisons separately.

## Non-Goals

No promotion of private evidence, simulation of missing scenes or live certification. See #494 and #900.
