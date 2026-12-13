## Context

The stage 2 inventory (#547) has common talent and popup gaps and additional Forever navigation and viewer item gaps. The two clients use different entry points for instance events.

## Goals / Non-Goals

Exercise callbacks, pooled widgets and timer transitions. Hardware input, taint, rendering, actual instance saves and missing Era listing labels remain outside the model (#547, #644, #701 and #747).

## Decisions

Use the virtual clock for pending and boot deadlines. Keep saved lockouts independent. Record one reply and ignore late replies. Reuse the existing popup pool and test both client definitions. Derive inherited methods from local scripts and count empty hooks as defaults.

## Risks / Trade-offs

Focused tests drive dialogs directly. The group listing test supplies two missing Era labels. Source-backed tests can preserve raw plural tokens that the client resolves at draw time.
