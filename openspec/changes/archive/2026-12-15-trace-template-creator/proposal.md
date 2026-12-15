## Why
A tooltip created in test setup attributed missing initialization helpers to addon code (#897).
## What changes
Follow synchronous frame construction through the harness to its creator. Keep addon dependencies visible.
