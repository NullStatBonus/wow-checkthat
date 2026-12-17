## Why
Blocked actions can return without raising an error. Tests could pass verification after a blocked operation or retain HIGH confidence after table violations (#951, #950).

## What Changes
Report these violations at each load boundary and reject blocked actions in forced verification.

## Impact
Level 9 addon tests, verification and confidence reporting on both clients.
