## Decisions
Reuse the state checks from ctx.assertClean. Forced verification fails a test. Ordinary tests report the test name in a Level 9 state violation warning and lower confidence for the affected client. This keeps tests of intentional denial possible.

## Non-Goals
No secure action simulation or VM interception of transient table changes (#869).
