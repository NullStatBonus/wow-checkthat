## Why
A probe can retain a widget check across a client update. The guide then overlooked completed runs and disputes on the newer session build.

## What changes
Report the newer same-interface session separately. Use that build for handoff decisions and preserve the widget build for verification.

## Impact
Add optional sessionBuild in verification report format 16. Earlier reports keep the original handoff behavior.
