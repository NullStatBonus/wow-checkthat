## Why
Build labels and populated samples cannot detect a regression in the candidate simulator (#494, #567).

## What Changes
Run the focused calibration suite against the extracted tree and check sample consumption on each client. Include left panel transitions.

## Impact
Private candidate verification now requires successful calibration before considering live evidence.
