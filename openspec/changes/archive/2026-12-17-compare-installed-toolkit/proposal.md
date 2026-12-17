## Why
The installed skills and checkout can have identical guidance and version numbers but different simulation data or tools (#964).

## What Changes
Expose a read-only comparison for the installed toolkit directory. Both skills use it when a trusted checkout is available.

## Impact
The checkout provides the comparison command. The ZIP gate and installed runtime remain independent of a local checkout.
