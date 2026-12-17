## Decisions
Keep 264 complete before/error/after comparisons. Check the initial font string text and the cursor setter result separately. Record cursor positions only between the existing EditBox text and cursor setters. Focused reads remain getter-only.

## Non-Goals
No assumption about which setter determines the initial cursor position. The missing-font write mismatch and cursor state remain open under #899. No new live run.
