## Context

Level 9 consumes XML metadata from a committed slice. The extractor retains earlier definitions. Both group finder folders declare a group display template but the Era TOC omits the expansion listing.

## Goals / Non-Goals

Recover metadata from existing sources and detect future drift. Preserve level 8. Leave live rendering and obsolete template detection outside this change.

## Decisions

Use deterministic path ordering. Exclude the expansion-only group listing from Era extraction. Apply atlases to XML texture parts and remove the hand-built damage meter bar texture. Generate a temporary candidate using both pinned trees and compare it to the committed slice.

## Risks / Trade-offs

Regeneration takes additional setup time. The extractor retains entries missing from the input and cannot identify obsolete definitions. The refresh preserved all prior fields and array elements on both clients.
