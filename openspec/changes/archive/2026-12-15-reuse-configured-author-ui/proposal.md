## Why
Author preparation ignored configured local UI files. It could download another checkout even though the addon tests used an existing one.

## What changes
Use the same environment lookup as the coverage probe and verify the configured client before checking providers. Preserve toolkit cache setup for unconfigured clients.

## Impact
Author preparation, skill guidance and setup documentation for #848.
