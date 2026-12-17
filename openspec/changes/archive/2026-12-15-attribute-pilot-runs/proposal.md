## Why
The candidate version alone can obscure which version saved a live run. Separate runs can also hide a broken reload (#567).

## What Changes
Report writer versions for finished runs matching every step. Require one such run per client for the release pilot.

## Impact
General addon reports still accept focused runs. Format 12 adds optional provenance.
