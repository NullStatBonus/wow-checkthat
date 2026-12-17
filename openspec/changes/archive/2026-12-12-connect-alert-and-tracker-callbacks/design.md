## Context

The census records queue limits but omits infinite values, pooled frame bindings and executable callbacks. Some UI files depend on XML startup or client overrides.

## Goals / Non-Goals

Exercise queue state and supported callbacks in #744. Native rendering, automatic game dispatch, secure execution and unmeasured behavior remain outside this batch of #547.

## Decisions

Use census instances and client queue limits. Create frames on display and count missing setup only when called. Delay camping text until the first timer update. Load selected UI files in client order with rollback for failed overrides. Bind chat rows by identity and isolate audio callbacks from unrelated settings.

## Risks / Trade-offs

Source drift can invalidate dependencies. Keep unmatched rows unresolved and preserve working base methods on failed overrides. Direct handler tests cannot prove XML startup or visible layout.
