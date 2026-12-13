## Context

Stage 2 tracks all census paths separately from the names used by addons (#547). Unit menus repeat inherited methods across many tables (#679).

## Goals / Non-Goals

Model shared behavior and preserve client-specific overrides. Keep remaining dynamic visibility, translations and protected actions separate from menu assembly (#679). Full chat layout and native reset behavior remain open (#743). Unavailable XML children still limit custom controls (#547).

## Decisions

Use the final method definitions in each client tree to group buttons by their overrides. Skip overrides until a specific implementation exists. Return one nil for explicit nil getters and leave empty hooks uncredited. Retain installed source methods. Test the getter results against the configured trees and verify menu registration separately.

## Risks / Trade-offs

A large gain in paths represents shared behavior. Report individual calls, incomplete tables and full path counts separately. Menu order does not prove visibility or action success.
