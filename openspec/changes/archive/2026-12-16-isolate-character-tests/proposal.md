## Why

The character file kept a single worker busy for the entire suite. A module-level widget cache also retained discarded clients through getter closures (#845).

## What Changes

Split 1,687 cases into four groups, keep direct invocation and file filters, and give each client ownership of its widget method cache. Exclude cached fixture decoding from the active addon budget and correct two stale expectations exposed by the run (#916).

## Impact

Developer tests and simulator memory use. The runner reports one result per group. No new dependencies or addon changes.
