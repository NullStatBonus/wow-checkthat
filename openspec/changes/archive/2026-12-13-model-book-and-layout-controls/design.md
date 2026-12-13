## Context

Stage 2 (#547) compares active methods on Era and Forever with local UI scripts. Several tooltip controls share pools, while reward selection and padding differ by client.

## Goals / Non-Goals

Exercise state and callback order. Full flyout layout, protected input, rendering, native persistence and missing template children remain outside these tests (#547, #644, #701 and #747).

## Decisions

Replace duplicate meter methods with shared edit-mode handling. Dispatch dirty settings by client enum. Keep the upstream layout limit result even if the reason is nil. Reuse progress bar logic. Read tooltip dimensions through GetSize so addon overrides affect padding.

## Risks / Trade-offs

Era embedded tooltip scripts access a follower child absent from the Classic XML. Fixtures explicitly provide that child. Layout tests supply controlled specialization, serialization and clipboard functions.
