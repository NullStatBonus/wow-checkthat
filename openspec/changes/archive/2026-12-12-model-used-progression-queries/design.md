## Context

Visible indices can change independently of the underlying fixture rows.

## Goals / Non-Goals

Address #584 through #587 without additional live tests.

## Decisions

Keep selections and watches on original faction rows. Apply visibility only to index queries. Return copies of structured fixture data.

## Risks / Trade-offs

Client source documents shapes. Hidden row selection and server-provided records remain simulated.
