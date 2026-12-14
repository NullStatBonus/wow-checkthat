## Context
Both clients expose trainer queries. Era auction callers consume multiple subclass returns and a numeric quote.

## Goals
Read the same records as existing queries.

## Decisions
Use the filtered service index and share per-unit deposit arithmetic across clients.

## Risks
A missing fixture price and a zero price both give zero on Era.

## Non-Goals
Native price calibration and multisell remain under #547.
