## Context

Graphics.lua reserves the first option for automatic selection. FrameUtil applies bounds to the automatic scale.

## Goals / Non-Goals

Support these stock paths from fixture data. Physical hardware behavior remains unverified under #547.

## Decisions

Reuse the automatic height scale and the existing outline flag. Model a single display and unit density by default. Use the highest monitor ID to preserve sparse mode fixtures. Prefer explicit ID 0 settings before primary display fallback.

## Risks / Trade-offs

A missing label lets the stock menu format a generic monitor name. Density is independent of the chosen UI scale. No host display is queried.
