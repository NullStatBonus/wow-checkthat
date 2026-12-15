# Design
Use the same candidate archive for the standalone live comparison and a separate offline invocation with both pinned UI trees. Keep evidence arguments out of the second invocation and validate its report independently. Include only public commit IDs and counts. Require comparable W13 frame relationships and a current value template alongside the per-call build checks.

## Non-Goals
The gate does not identify installed files by hash or change tag publication (#567). The UI provider count cannot establish the behavior of every provider (#848).
