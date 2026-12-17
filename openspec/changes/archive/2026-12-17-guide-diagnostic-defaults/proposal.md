## Why

A passing scenario can rely on a simulator default that needs player investigation. Regular handoff requires HIGH confidence and cannot guide that investigation (#957).

## What Changes

Add an opt-in diagnostic guide for defaults tied to verified scenario checks. Keep verification and ordinary handoff criteria unchanged.

## Impact

Authors can use existing replayed plan cards for investigation while the verification report stays failed.
