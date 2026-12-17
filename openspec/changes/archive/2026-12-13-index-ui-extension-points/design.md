## Context

Source loading preserves function origin through inherited mixins. The compiler cache discards source text after the first load.

## Goals / Non-Goals

Reuse explicit client declarations. Unmarked empty methods remain under review in #547.

## Decisions

Index only named method declarations followed immediately by reviewed override instructions. Match the installed function by method, source and declaration line. Require the existing empty-body check before marking it. Preserve the existing hook observer and default classification.

## Risks / Trade-offs

New wording or declaration styles may require review. Unknown instructions stay unresolved. Source annotations never establish modeled behavior.
