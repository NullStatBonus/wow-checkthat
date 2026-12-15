## Why

Addon code can call table methods or hook a legacy global without calling it. These paths were missing from usage evidence. Level 9 allowed explicit writes to frozen tables before a clean check.

## What Changes

Report direct table calls and optional hook candidates separately. Guard explicit writes. Test legacy auction hooks and widget signatures.

## Impact

Offline level 9, corpus analysis and author guidance. Existing plan formats and release scoring stay unchanged.
