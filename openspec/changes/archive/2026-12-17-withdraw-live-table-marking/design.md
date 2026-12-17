## Decisions
A protected call can return without an error while the client blocks an operation. Stop issuing table marking calls. Retain both records at login. Refuse key evidence when the saved log contains a forbidden CTProbe action because historical records lack session IDs. Compare each frozen operation and field change with a same-build offline replay.

## Non-Goals
No inference of the forbidden function name, no change to the immediate LuaJIT interception limitation (#869), and no live retries.
