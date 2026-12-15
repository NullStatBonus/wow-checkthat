## Why

C3 mistook a build identifier for the completed callback. P9 assumed an idle character (#905).

## What Changes

Wait for C3 and dispatch recorded P9 traffic through the simulated listener.
