## Context
The verifier already attributes matches to runs privately.

## Goals
Protect the end-to-end pilot and separate candidate identity from export provenance.

## Decisions
Count matched steps by run before aggregating. Export only normalized version strings or unknown.

## Risks
A writer version cannot identify installed file contents.

## Non-Goals
No change to ordinary publication or general focused verification (#567).
