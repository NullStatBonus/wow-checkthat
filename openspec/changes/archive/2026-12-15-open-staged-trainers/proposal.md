## Why
A trainer snapshot could fire TRAINER_SHOW, but addon calls to OpenTrainer had no effect.

## What Changes
Allow a supplied closed trainer to open once on either client at level 9.

## Impact
The fake client and its focused tests and author guides change. No addon or format changes.
