## Context

The client census contains the callback names. The previous late pass omitted two shared catalog addons, major factions and all specialized choice templates.

## Goals / Non-Goals

Reuse Blizzard display code. No checkout or entitlement changes. Broader inventory work remains under #547 and catalog state under #686.

## Decisions

Keep the existing game type filters, isolated popup registry and bootstrap exclusions. Load the template family in TOC order so base mixins exist before variants inherit them.

## Risks / Trade-offs

UI files can register callbacks on load. Exercise menu and popup isolation, disabled services and simulated timers. These tests cannot establish live rendering.
