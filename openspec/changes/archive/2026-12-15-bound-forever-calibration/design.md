## Decision
Use a build-pinned range list derived from the bundled full item catalog. Keep resumable data separate until all IDs reply. Limit each batch to eight IDs and stop on timeout. Keep the manual node-list reader separate from the legacy deep reader. Preserve earlier evidence on read failure. Pass the existing W13 wait signal back as a skipped part when no frame list is available.

## Non-Goals
Native validation remains under #900 and #887. The inventory investigation remains under #844. Neither command runs automatically.
