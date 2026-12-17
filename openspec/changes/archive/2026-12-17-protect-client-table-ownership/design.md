## Decisions

Remember shared objects by identity before loading the tested addon. Use weak keys so replacing a namespace does not retain an obsolete table. Both client documentation files restrict addon code to tables created by that addon.

## Non-Goals

General ownership between addons and enforcement of ordinary overwrites remain open in #869.
