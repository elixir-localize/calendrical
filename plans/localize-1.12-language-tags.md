# Localize 1.12 language tags

**Status:** planning, 2026-11-29

Localize 1.12 (unreleased on 2026-11-29; commits `14db9d75` to `cede7bbf` on its `main`) renames `LanguageTag`'s `cldr_locale_id` to `matched_locale_id`, adds `resolved_locale_id`, leaves `matched_locale_id` nil in `LanguageTag.new/1`, makes `LanguageTag.requested_subtags/1` public, walks parents on subtags, and matches Gettext locales as validated tags within `LanguageTag.default_distance/0`. This document records what each Calendrical site that reads a language tag does, and what changes when 1.12 is on hex.

## Sites reviewed

| Site | Reads | Decision |
|---|---|---|
| `Calendrical.Era.Names.catalog_locales/1` | `language` and `territory`, joined as text | Change on 1.12 |
| `Calendrical.Preference.calendar_from_locale/1` | `locale.ca`, `locale.fw`, `territory_from_locale/1` | No change |
| `Preference.territory_from/1`, `territory_calendar_override/2` | `territory_from_locale/1` | No change |
| `Preference.preferences_for_territory/1` | `territory_from_locale/1` of the process locale | No change |
| `Calendrical.Reform.normalize_territory/1` | `territory_from_locale/1` | No change |
| `Calendrical.calendar_from_locale/1` | delegates to `Preference` | No change |
| `first_day_for_locale/1`, `min_days_for_locale/1`, `weekend?/2`, `weekday?/2` | `territory_from_locale/1` | No change |
| `Calendrical.Formatter.Options` `:territory` | `territory_from_locale/1` | No change |
| `Calendrical.Gettext` `:interpolation` | MF2 bidi strategy, not a tag | Change on 1.12 |

* **Era names** — `catalog_locales/1` built `"bn_BD"` from the tag's `language` and `territory` and fell back to `"bn"`, which is rule 13's locale-as-text defect. Its `territory: nil` clause never matched, since a validated tag's territory is maximized (`bn` is bn-Beng-BD), so the territory was the likely one, not the requested one. Neither is what is wanted: the catalogue that serves a locale is the one that matches it as a tag, which is what `Localize.Locale.gettext_locale_id/2` answers. On localize 1.9 that function matches every locale to the backend's only catalogue (`en` and `fr-CA` give `"bn"`), so it cannot be used until 1.12, where it matches within the default distance and answers an error for a language with no catalogue (`en`, `hi-IN`, `as`, `und`). The change is in [localize-1.12.patch](localize-1.12.patch). The test "is the Bangla name for any Bangla locale, and English for another language" in `test/bangla_test.exs` holds both forms: Bangla for `bn`, `bn-BD`, `bn-IN`, `bn-Beng` and `bn-u-rg-inzzzz`, English for `en`, `en-BD`, `en-IN`, `fr` and `hi-IN`.

* **Territory sites** — every other site reads a territory through `Localize.Territory.territory_from_locale/1`, which takes a `-u-rg-` region override first and then the tag's maximized territory. That is the territory CLDR keys week data and calendar preferences by (TR35, "Region Override" and likely subtags), so `fr` takes France's first day of the week. The requested territory (`requested_subtags/1`) would leave `fr` with none. These sites keep the likely territory, and none reads `language`, `script`, `cldr_locale_id` or `canonical_locale_id`.

* **Constructors and ids** — Calendrical calls neither `LanguageTag.new/1` nor `LanguageTag.parse/1`, never re-parses `canonical_locale_id`, and reads neither `cldr_locale_id` nor `Localize.Locale.cldr_locale_id_from/1`, so the rename and the nil `matched_locale_id` need no change. Calendrical compiles with warnings as errors against localize `main` at `cede7bbf`.

* **Bidi isolates in exception messages** — not a language tag change, but found here. From localize 1.8.0 (`bf6e76f9`), `Localize.Gettext.Interpolation` formats with TR35's Default Bidi Strategy, so every Calendrical exception message wraps the values it names in U+2068 and U+2069 (`"\u2068{2026, 2, 30}\u2069 is not a date of …"`). On localize 1.9 and on `main`, 69 tests fail for this alone (64 in `test/exception_message_test.exs`, `test/missing_fields_error_test.exs` and seven others, and 5 doctests); on 1.6.0 all pass. Localize keeps its own exception messages free of isolates with an internal `bidi: :none` interpolator, and 1.12 makes that public (`dd77f5b1`: `use Localize.Gettext.Interpolation, bidi: :none`). The patch adds `Calendrical.Gettext.Interpolation`, made that way, as the backend's `:interpolation`, since Calendrical's messages are developer-facing English as Localize's are; the one test asserting the backend's interpolation module is changed to match.

* **Struct literals** — Localize's `Localize.Credo.StructLiteral`, run over Calendrical, reports 61 literals (23 in `lib`, 38 in `test`): `Date`, `Geo.Point`/`Geo.PointZ`, `Duration`, `Inspect.Opts`, `Calendrical.Info` and exception structs. None is a `LanguageTag`, and none depends on 1.12; they are a separate item in `TODO.md`.

## Tasks

* [ ] **Apply the 1.12 patch** — `git apply plans/localize-1.12.patch` (era names by `gettext_locale_id/2`, and `Calendrical.Gettext.Interpolation` with `bidi: :none`), raise the requirement to `{:localize, "~> 1.12"}`, run `mix test`, add CHANGELOG lines, and delete the patch. With the patch, the full suite passed against localize `main` at `cede7bbf` on 2026-11-29: 8,452 tests, 8 excluded.
