## Context

CheckThat supplies the bare profile name to the settings header. The login message and command output use different sentences.

## Goals / Non-Goals

Keep the active profile identifiable on all pages. Leave chat, data, the form binding key and the shared LTT renderer unchanged.

## Decisions

Use the window's existing scope callback. Read the current name on each refresh. Pass the escaped name to a single localized format string. Refresh the native window on an AceDB profile change because a registry update alone can leave the old name on screen.

## Risks / Trade-offs

Show `Profile: Unavailable` if the name is missing. Saved names may contain markup. Check the rendered text after a switch and across navigation on both clients.
