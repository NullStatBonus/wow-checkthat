## Why

A missing callback throws before addon code runs. A table can also appear to contain an unsaved setting because its metatable supplies it. Both cases verified required checks on both clients (#935).

## What Changes

Require actual callability and stored key presence for scenario credit. Preserve the ordinary test result. Retain rejection across reused labels.

## Impact

Offline entry runner, required scenario verification, regression tests and author guidance. No addon or wire-format change.
