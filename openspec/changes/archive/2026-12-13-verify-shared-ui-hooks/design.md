## Context
The source loader installs methods before packaged fallbacks. A fallback that marks a hook only when installed misses an empty client implementation.

## Goals / Non-Goals
Preserve working client overrides. Keep disabled features deferred. Do not implement empty callbacks.

## Decisions
Reuse the existing control hook and inheritance generator. Review only the new hook rows whose original functions match the parent definition. Keep the packaged behavior manifest unchanged. The runtime checks for an empty body before observing a call.

## Risks / Trade-offs
Hook identity is build-specific. Regenerate and review the manifests after a client change.
