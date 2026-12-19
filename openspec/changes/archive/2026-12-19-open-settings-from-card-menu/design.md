# Design

## Context

`Card.RunMenu` supplies items to both game menu APIs. `Options.Open` owns the standalone settings dialog.

## Goals / Non-Goals

Open Home from the active card. Keep the current run and its results in place. Keep the existing confirmation fallback on clients without menus.

## Decisions

Use a callback that calls `ns.Options.Open("home")`. A direct function reference could pass a menu button as the page argument. Routing through the slash parser would add another dependency.

Put Settings before the two actions that ask for confirmation. This keeps Import at the top.

## Risks / Trade-offs

An open settings panel can cover the card. Returning to the card must preserve the selected step. Exercise that path after recording a result.
