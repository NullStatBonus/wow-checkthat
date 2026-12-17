## Why

The toolkit gate ignored unrecognized player instructions. A RowCheck claim could include unexpected categories or even a failed offline block (#946).

## What Changes

Compare every nonempty instruction in the packaged guide with the expected sequence. Check categories against unresolved steps and reject an offline block for this pilot.

## Impact

The checks apply to the packaged pilot and the candidate comparison. Other addons can still use offline blocks.
