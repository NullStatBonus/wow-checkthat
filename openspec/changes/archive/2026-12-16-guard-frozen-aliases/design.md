## Decisions
Use the existing guard and preserve alias identity. Test both clients and keep the mutable-table behavior in the original functions. The native probe verified freeze identity and flag changes. These new tests check the simulator rule without claiming native error text or timing.

## Non-Goals
Direct assignment restrictions and ownership remain under #869. No runtime replacement or stock UI edits.
