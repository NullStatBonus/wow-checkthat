## Context
The chat registry keeps public commands in a proxy after import. A failed file can leave a partial registration.

## Goals / Non-Goals
Resolve public callbacks with captured aliases. Exclude script evaluation, private commands and unsupported dependencies (#789). Do not extend plan permissions.

## Decisions
Check the command key, source file, successful load and remaining census stub before binding. Block generic table installation and fallback writes into the live registry. Keep no-argument matching separate from state driver parsing. Toggle a selected pet only for the direct GUID call.

## Risks / Trade-offs
Source handlers rely on simulated engine state. Inventory credit does not verify live UI or service results.
