## Context

Stage 2 (#547) compares the packaged harness to each client's UI scripts. Direct generic confirmation requests can precede the wrapper that used to install their callbacks.

## Goals / Non-Goals

Exercise control state and dispatch. Full XML startup, custom gossip panels, travel menus, private chat state, protected actions and rendering remain outside these tests (#547, #644, #701, #747).

## Decisions

Replace only matching census placeholders. Install confirmation callbacks before first use and retain the wrapper fallback for incomplete surfaces. Reuse channel membership logic for password and invitation prompts.

## Risks / Trade-offs

Fixtures isolate private UI state. They verify callback arguments and control state without verifying server acceptance.
