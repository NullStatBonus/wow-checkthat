## Context

Shared command code uses family overrides. Forever opens Who through the group finder. Accessibility templates depend on the existing text size registry.

## Goals / Non-Goals

Cover active callbacks on Classic Era and Forever. Leave server delivery (#674), full settings initialization (#623), native rendering and disabled features (#547) outside this change.

## Decisions

Replace generated entries only. Keep drafts inert. Initialize group finder tabs on panel access. Load accessibility mixins while retaining one text size registry. Keep empty hooks out of substantive coverage.

## Risks / Trade-offs

Font and atlas fixtures support layout assertions only. Run the same checks with and without local UI Lua to detect differences.
