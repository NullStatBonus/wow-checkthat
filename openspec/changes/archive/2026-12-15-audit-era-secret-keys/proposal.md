## Why
Era exposes DisallowSecretKeys and secret proxies, but a retained key escapes the explicit clean check.

## What Changes
Share the retained-key audit across the two client entry points.

## Impact
Level 9 explicit checks only. Both functions retain defaulted status.
