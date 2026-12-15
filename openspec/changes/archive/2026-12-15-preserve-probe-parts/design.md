## Decisions
Stage new rows locally. For merges, share untouched rows and replace each scheduled function in the staged map. Publish metadata and rows before the completion callback.
## Non-Goals
No new calls, automatic retries, or inference about legacy partial scans. Keep the inventory quarantine (#844) and calibration work (#494).
