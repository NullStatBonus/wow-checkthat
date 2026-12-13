## Context

The pinned Forever tree supplies the missing display logic.

## Goals / Non-Goals

Reuse stock callbacks with controlled inputs. Live rendering and remaining gaps stay under #547.

## Decisions

Select Forever scripts during late loading. Skip archaeology bootstrap and localization. Assert provider identity before exercising callbacks.

## Risks / Trade-offs

Synthetic frame children isolate callbacks but cannot establish full panel behavior. Compare both client inventories for losses.
