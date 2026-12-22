## Context

The incoming #1036 branch already renders Profiles, review and part of Appearance with the library. Direct UI paths bypass the same gates.

## Goals / Non-Goals

Use shared widgets on all addon-owned surfaces. Keep the game responsible for secure clicks. Keep application choices and saved values in the model. Leave offline tools and the in-flight rendered plan changes intact.

## Decisions

Bridge existing callbacks with NewSettingsRegistry. Create one native window for all routes. Use scoped control operations for draft notes and import. Use split tracker actions, labelled progress and a bounded picker. Keep the secure action a separate sibling and defer protected changes through lockdown.

## Risks / Trade-offs

Controls can outlive a step, plan or profile. Guard the owner on every consequential callback. A failed presentation stops at a usable explanation and supports explicit retry. Never dispatch on a redraw. Simulation does not grant live verification.

## Migration Plan

Validate UI, packaging and policy on both clients. Restore the entire previous package for rollback. Do not swap the runtime alone.
