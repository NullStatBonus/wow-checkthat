## Context

Stage 2 work in #606 through #610 covers queries used by scanned addons.

## Goals / Non-Goals

Keep stored values and related lookups consistent. Server eligibility and live measurement stay outside this batch.

## Decisions

Prefer current fixture rows to idle measurements. Keep absent values distinct from false. Separate character titles from program icons.

## Risks / Trade-offs

Legacy profile positions can omit the left anchor. Preserve the supplied tuple length and offsets.
