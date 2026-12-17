## Context
The census records the post-login array shape. Dependency order and the family TOCs identify which scripts populate that array.

## Goals / Non-Goals
Reuse Blizzard callbacks, the private CVar registry and public action bar overrides. Do not repeat startup notifications or infer Mac registration order.

## Decisions
Read Shared before Frame. Resolve the family colorblind XML script at the addon root. Collect registrations on an isolated queue. Verify file order, queue length, successful loads and each closure origin before filling untouched slots.

## Risks / Trade-offs
Slot identities are inferred from source. A new client order needs review. A count alone cannot detect a file that registers twice while another registers nothing.
