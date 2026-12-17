## Context

Both clients expose event and console queries. Only Forever has the selected panel entry points.

## Goals

Distinguish event identities and samples, deliver world and social changes and preserve stock panel loading.

## Decisions

Restore the previous event on callback return. Copy script and item records. Keep script text inert. Keep location and help responses fixture driven.

## Risks

The probe did not measure native event IDs, profile times or console colors. Tests must supply them.

## Non-Goals

Live event timing (#545), transaction results (#547) and complete panel rendering (#753).
