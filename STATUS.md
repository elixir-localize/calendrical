# Status

**Status:** active, 2026-12-01

**Blocked on:** localize ~> 1.12

Calendrical is built on Localize 1.12, CLDR 49 and Astro 2.10; 2.5.0 is the current release (2026-11-01). 2.6.0 is ready and waits on Localize 1.12.0 on hex: every calendar a caller supplies is a calendar module, and a CLDR calendar type is refused with `{:error, %Calendrical.InvalidCalendarModuleError{}}`.

Decided 2026-09-28, with Localize: Calendrical moved to CLDR 49 in one significant release, 2.0.0, rather than two a fortnight apart; the CHANGELOG and the [migration guide](guides/migration.md) list its changes.
