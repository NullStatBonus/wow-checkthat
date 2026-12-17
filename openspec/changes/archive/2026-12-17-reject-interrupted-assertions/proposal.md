## Why
A required scenario could receive credit after a test caught an exception during comparison or formatting and reused the label (#922).

## What Changes
Account for every started assertion when evaluating required labels.

## Impact
Required scenario evidence on both clients. Ordinary test execution stays compatible.
