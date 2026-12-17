## Why
The runner overwrote dependency updates during login and lost stored data when a load-on-demand addon stayed closed. Controls exposed extra children and changed their natural text widths under wrapping. Imports could relabel old readings with a newer build.

## What Changes
Restore saved data per addon, use native edit regions and XML layer metadata, preserve text width and track build provenance per reading. Register open calibration questions separately from automated collection.

## Impact
Level 9 behavior, generated templates, gap import format 2 and calibration checks on Era and Forever. Older offline levels keep their templates. No new client queries.
