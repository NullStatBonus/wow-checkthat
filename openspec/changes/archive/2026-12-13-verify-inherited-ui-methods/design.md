## Context

Issue #750 tracks inherited methods. Most candidates are map pins, map providers and shared callbacks.

## Goals / Non-Goals

Reuse the same implementation across verified child paths. Remaining defaults and unverified source paths stay under #547. The method count does not measure distinct implementations or native fidelity.

## Decisions

Compare source function identity and its named declaration after the active client files load. Require the child to have been installed by the source loader. Exclude skipped definitions, empty methods and default providers. Bind only existing child stubs on the same client build and provider. Keep local source overrides intact. The inventory reports the parent path for each reused method.

## Risks / Trade-offs

A local source update can change inheritance without changing a captured name. Regenerate and compare both lists when client data or source changes. The package can reproduce a parent model's limitations across children. Tests check receiver state, overrides and provenance.
