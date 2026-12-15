## Context

Era loads middleclass from SharedXML. Forever uses a dedicated addon. Each library owns a private class registry.

## Goals

Preserve identity across addon and tutorial constructors and keep fallback support.

## Decisions

Read the applicable TOC before loading other class providers. Check exported functions against the same file. Retain existing tutorial behavior. Keep request traces separate from outcomes.

## Risks

Historical kiosk and talent callers establish fixture shapes only. The model does not infer account or progression changes.

## Non-Goals

No credentials, server transactions or inactive mode activation. Remaining loader and API gaps stay under #753 and #547.
