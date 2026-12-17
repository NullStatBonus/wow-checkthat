## Decisions
Follow only the registered function through the wrapper chain. Inspect the original on entry and the hook after the original returns. Restore the enclosing observer after nested dispatch. Reuse the existing source filter and single dispatch credit.

## Non-Goals
Do not trace arbitrary helpers or infer native payloads.
