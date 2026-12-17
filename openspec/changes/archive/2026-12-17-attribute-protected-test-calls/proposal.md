## Why
A protected addon query could lose its caller and earn HIGH confidence despite an unsupported answer (#966).

## What Changes
Preserve the target of direct pcall calls in level 9 test callbacks.

## Impact
Confidence and measurement counts can now include previously missed calls.
