## Context
Seeded runs compare a clean addon with one temporary edit per defect.

## Goals
Reject incorrect failure attribution and incomplete reports on both clients.

## Decisions
Match the uncaught equality failure to its label, source location and diagnostic. Share the case and confidence checks across verification commands. Force error reporting during verification. Use the existing XML child builder before calling stock scroll methods.

## Risks
Source location differences can reject a valid detection. Exercise both simulator modes and serial and parallel workers.

## Non-Goals
Live measurements remain separate under #494. Controlled defects track #495.
