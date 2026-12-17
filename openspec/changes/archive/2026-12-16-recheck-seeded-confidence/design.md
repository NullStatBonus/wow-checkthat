## Decisions

Share the existing release check in the seeded runner. Validate each client's controls and use the results for its offline verdict and the combined seeded flag. Keep the runner's failure flag authoritative.

## Non-Goals

These checks apply to the controlled fixtures. Addon tests may still verify pure logic without input. No new live claims.
