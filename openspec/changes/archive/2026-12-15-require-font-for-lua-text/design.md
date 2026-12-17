## Decisions
Track regions created through CreateFontString. Use the existing SetFont and SetFontObject state. Treat a supplied font template as a font reference. A failed nonempty write leaves prior text unchanged. Keep synthesized XML labels separate because their field inventory does not retain inherited fonts. Use the pinned XML font names when available and GameFontNormal as a fallback for synthetic labels.

The Forever swing timer fixture also needs the range and fonts from Blizzard_SwingTimer.xml lines 21, 36 and 41 (#912). A bare status bar still starts without a range.

## Non-Goals
No inference about empty strings, validation of font paths or unknown templates. No change to levels 1 through 8. The edit box cursor transition remains open in #899.
