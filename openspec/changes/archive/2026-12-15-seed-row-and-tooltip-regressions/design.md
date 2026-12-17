## Decisions
Create a template button inside an anonymous row with an addon label. Click it before and after rebinding. Check the relative line count and title on a cached tooltip independently of locale.
## Non-Goals
Rendering and clipping still require the visual pilot (#496). Downstream fixture migration (#892) and standalone template attribution (#897) remain separate. The annotation control uses the existing GameTooltip on both clients.
