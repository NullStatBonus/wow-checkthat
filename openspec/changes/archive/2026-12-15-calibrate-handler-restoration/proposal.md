## Why
The release check could miss changes in error handler behavior despite available observations on both clients.

## What Changes
Require H10 replay with each captured handler round trip.

## Impact
Offline calibration and candidate verification use the existing measurements.
