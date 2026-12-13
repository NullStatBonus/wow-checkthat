## Context

Stage 2 (#547) measures active inventory on Era and Forever. Some local UI handlers read settings through a registry frame whose generic getters return placeholders.

## Goals / Non-Goals

Model explicit callbacks and observable state. Hardware input, camera motion, secure execution, automatic XML startup, rendered prompts and individual tutorial scripts remain outside this change (#547, #644, #701, #747).

## Decisions

Read current settings directly on the census registry. Reuse binding groups and track key ownership across stacked sets. Use the existing class library for tutorial inheritance. Construct header children from fixture data.

## Risks / Trade-offs

Direct reads omit cache invalidation and automatic change dispatch. Callers supply frame children, unit data and explicit transitions.
