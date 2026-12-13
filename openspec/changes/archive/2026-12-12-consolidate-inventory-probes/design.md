## Context

Issue #680 consolidates known evidence needs for #547. The installed Forever build needs a clean census under #519.

## Goals / Non-Goals

Finish the currently needed reads in one login per client. Protected actions, unavailable states and server outcomes remain outside this pass under #547.

## Decisions

Only fixed no-argument queries and two frame methods run. Process at most three per frame outside combat. Keep saved data by build. Replace a prior result only after the last job. Keep private strings, errors, secrets and tables out of the report.

## Risks / Trade-offs

A missing function may be load-on-demand. An idle result does not describe every state. Live-client behavior still needs confirmation.
