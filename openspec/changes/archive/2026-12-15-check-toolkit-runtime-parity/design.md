## Decisions

Use Make's existing package list to compare the extracted runtime with the checkout. Check the generated version separately. Validate each client's strict checks, step links, missing live evidence and empty observation lists. Keep current failure reports for CI diagnosis.

## Non-Goals

The gate checks trusted build output. This does not certify a live client or publish a release. See #526 and #538.
