# Status

**Status:** active, 2026-12-22

Calendrical is built on Localize 1.14, CLDR 49 and Astro 2.12; 2.6.1 is the current release (2026-12-22). In 2.6.0 every calendar a caller supplies became a calendar module, and a CLDR calendar type is refused with `{:error, %Calendrical.InvalidCalendarModuleError{}}`.

Decided 2026-09-28, with Localize: Calendrical moved to CLDR 49 in one significant release, 2.0.0, rather than two a fortnight apart; the CHANGELOG and the [migration guide](guides/migration.md) list its changes.
