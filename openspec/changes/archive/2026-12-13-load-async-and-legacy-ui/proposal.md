## Why
Both clients have a stock asynchronous request factory. Legacy API files also supply callbacks and aliases that the top-level scanner misses.

## What Changes
Load the asynchronous request TOC and selected compatibility files. Isolate namespace writes and install only unresolved globals after existing providers.

## Impact
Source-enabled offline level 9 on Era and Forever. No changes to addon code or the public runner API.
