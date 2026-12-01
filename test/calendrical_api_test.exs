defmodule Calendrical.ApiTest do
  @moduledoc """
  Tests for the `Calendrical` top-level API: period navigation,
  weekend/weekday classification, weekday numbering, localization
  shortcuts, and utility conversions.

  """

  use ExUnit.Case, async: true

  @sunday ~D[2026-07-05]

  describe "calendar identifiers" do
    test "each additional calendar resolves from its identifier and its IXDTF spelling" do
      for {identifier, calendar} <- Calendrical.additional_calendars() do
        ixdtf = identifier |> Atom.to_string() |> String.replace("_", "-")

        assert Calendrical.calendar_from_cldr_calendar_type(identifier) == {:ok, calendar}
        assert Calendrical.calendar_from_cldr_calendar_type(ixdtf) == {:ok, calendar}
      end
    end

    test "every calendar Calendrical implements has an identifier that resolves to it" do
      {:ok, modules} = :application.get_key(:calendrical, :modules)

      calendars =
        Enum.filter(modules, fn module ->
          Code.ensure_loaded?(module) and function_exported?(module, :date_to_iso_days, 3) and
            function_exported?(module, :days_in_month, 2) and library_module?(module)
        end)

      unreachable =
        Enum.reject(calendars, fn calendar ->
          Calendrical.calendar_from_cldr_calendar_type(calendar.cldr_calendar_type()) ==
            {:ok, calendar} or calendar in Map.values(Calendrical.additional_calendars())
        end)

      assert unreachable == []
    end
  end

  describe "period navigation" do
    test "next/2 across period types" do
      assert Calendrical.next(@sunday, :day) == ~D[2026-07-06]
      assert Calendrical.next(@sunday, :week) == ~D[2026-07-12]
      assert Calendrical.next(@sunday, :month) == ~D[2026-08-05]
      assert Calendrical.next(@sunday, :quarter) == ~D[2026-10-05]
      assert Calendrical.next(@sunday, :year) == ~D[2027-07-05]
    end

    test "previous/2 across period types" do
      assert Calendrical.previous(@sunday, :day) == ~D[2026-07-04]
      assert Calendrical.previous(@sunday, :week) == ~D[2026-06-28]
      assert Calendrical.previous(@sunday, :month) == ~D[2026-06-05]
      assert Calendrical.previous(@sunday, :year) == ~D[2025-07-05]
    end

    test "current/2 returns the date itself for its own period" do
      assert Calendrical.current(@sunday, :week) == @sunday
      assert Calendrical.current(@sunday, :quarter) == @sunday
    end

    test "month navigation clamps at month end" do
      assert Calendrical.next(~D[2026-01-31], :month) == ~D[2026-02-28]
    end

    test "navigation works on non-ISO calendars" do
      {:ok, julian} = Date.convert(@sunday, Calendrical.Julian)
      assert Calendrical.next(julian, :day) == Date.add(julian, 1)
    end
  end

  describe "weekend and weekday classification" do
    test "weekend?/1 and weekday?/1 with the default territory" do
      assert Calendrical.weekend?(~D[2026-07-04])
      refute Calendrical.weekend?(~D[2026-07-06])
      assert Calendrical.weekday?(~D[2026-07-06])
      refute Calendrical.weekday?(@sunday)
    end

    test "valid territories without CLDR week data take world defaults" do
      # :XX is a private-use ISO code: valid, but absent from CLDR
      # week data. These previously looped forever.
      assert Calendrical.min_days_for_territory(:XX) == {:ok, 1}
      assert Calendrical.first_day_for_territory(:XX) == {:ok, 1}
      assert Calendrical.weekend(:XX) == {:ok, [6, 7]}
      assert Calendrical.weekdays(:XX) == {:ok, [1, 2, 3, 4, 5]}
      assert {:ok, _calendar} = Calendrical.calendar_for_territory(:XX)
    end

    test "weekend days differ by territory" do
      # Saudi Arabia's weekend is Friday and Saturday.
      assert Calendrical.weekend(:SA) == {:ok, [5, 6]}
      assert Calendrical.weekdays(:US) == {:ok, [1, 2, 3, 4, 5]}
      assert Calendrical.weekend?(~D[2026-07-03], territory: :SA)
      refute Calendrical.weekend?(@sunday, territory: :SA)
    end
  end

  describe "weekday numbering" do
    test "iso_days_to_day_of_week returns the documented 1..7 range" do
      # 2026-07-06 is a Monday, 2026-07-05 a Sunday.
      monday_days = Calendrical.date_to_iso_days(~D[2026-07-06])
      sunday_days = Calendrical.date_to_iso_days(@sunday)

      assert Calendrical.iso_days_to_day_of_week(monday_days) == Calendrical.monday()
      assert Calendrical.iso_days_to_day_of_week(sunday_days) == Calendrical.sunday()
    end

    test "weekday constants cover the week" do
      assert Calendrical.monday() == 1
      assert Calendrical.tuesday() == 2
      assert Calendrical.wednesday() == 3
      assert Calendrical.thursday() == 4
      assert Calendrical.friday() == 5
      assert Calendrical.saturday() == 6
      assert Calendrical.sunday() == 7
    end
  end

  describe "kday invariants with the 1..7 weekday range" do
    test "kday_on_or_before returns the same day when it matches" do
      assert Calendrical.Kday.kday_on_or_before(@sunday, 7) == @sunday
      assert Calendrical.Kday.kday_on_or_before(@sunday, 1) == ~D[2026-06-29]
    end

    test "kday_on_or_after returns the same day when it matches" do
      assert Calendrical.Kday.kday_on_or_after(@sunday, 7) == @sunday
      assert Calendrical.Kday.kday_on_or_after(@sunday, 1) == ~D[2026-07-06]
    end
  end

  describe "localization shortcuts" do
    test "localize month and weekday names" do
      assert Calendrical.localize(@sunday, :month, locale: :en) == "Jul"
      assert Calendrical.localize(@sunday, :day_of_week, locale: :en) == "Sun"
    end

    test "localize days_of_week returns the numbered week" do
      days = Calendrical.localize(@sunday, :days_of_week, locale: :en)
      assert {1, "Mon"} in days
      assert {7, "Sun"} in days
      assert length(days) == 7
    end

    test "localize days_of_week returns the whole week for a day in a short calendar week" do
      # 1 Tishri 5787 is a Saturday, alone in its year's week 1
      days = Calendrical.localize(~D[5787-01-01 Calendrical.Hebrew], :days_of_week, locale: :en)
      assert length(days) == 7
      assert hd(days) == {1, "Sun"}
      assert List.last(days) == {7, "Sat"}
    end
  end

  describe "cyclic year localization" do
    test "localizes the sexagesimal cycle name for lunisolar calendars" do
      chinese = Date.convert!(@sunday, Calendrical.Chinese)

      # 2026 is 丙午 (bing-wu), position 43 in the cycle.
      assert Calendrical.localize(chinese, :cyclic_year, locale: :en) == "bing-wu"
      assert Calendrical.localize(chinese, :cyclic_year, locale: :ja) == "丙午"
    end

    test "falls back to the numeric year for calendars without cyclic names" do
      assert Calendrical.localize(@sunday, :cyclic_year, locale: :en) == "2026"
    end
  end

  describe "inspect/2" do
    test "renders dates in any calendar with the sigil form" do
      julian = Date.convert!(@sunday, Calendrical.Julian)

      assert Calendrical.inspect(@sunday, []) == "~D[2026-07-05]"
      assert Calendrical.inspect(julian, []) == "~D[2026-06-22 Calendrical.Julian]"
    end

    test "accepts Inspect.Opts as used by IEx.configure" do
      julian = Date.convert!(@sunday, Calendrical.Julian)

      assert Calendrical.inspect(julian, Inspect.Opts.new([])) ==
               "~D[2026-06-22 Calendrical.Julian]"
    end

    test "renders date ranges and arbitrary terms" do
      range = Date.range(@sunday, Date.add(@sunday, 3))
      assert Calendrical.inspect(range, []) =~ "Date.range"
      assert Calendrical.inspect(%{a: 1}, []) == "%{a: 1}"
    end
  end

  describe "wrappers and conversions" do
    test "date-taking wrappers" do
      assert Calendrical.week_of_year(@sunday) == {2026, 27}
      assert Calendrical.quarter_of_year(@sunday) == 3
      assert Calendrical.year_of_era(@sunday) == {2026, 1}
    end

    test "convert/2 between calendars" do
      assert Calendrical.convert(@sunday, Calendrical.Julian) ==
               {:ok, ~D[2026-06-22 Calendrical.Julian]}
    end

    test "validate_calendar/1" do
      assert Calendrical.validate_calendar(Calendrical.Persian) == {:ok, Calendrical.Persian}

      assert {:error, %Calendrical.InvalidCalendarModuleError{}} =
               Calendrical.validate_calendar(NotACalendar)
    end

    test "modified_julian_day/1" do
      assert Calendrical.modified_julian_day(@sunday) == 61_226.0
    end

    test "date_from_day_of_year/2 tags the result with its calendar" do
      assert Calendrical.date_from_day_of_year(2026, 100) ==
               ~D[2026-04-10 Calendrical.Gregorian]

      assert Calendrical.date_from_day_of_year(2024, 60) ==
               ~D[2024-02-29 Calendrical.Gregorian]

      # A non-default calendar's fields must carry that calendar.
      julian = Calendrical.date_from_day_of_year(2026, 100, Calendrical.Julian)
      assert julian.calendar == Calendrical.Julian
      assert {:ok, _iso} = Date.convert(julian, Calendar.ISO)
    end
  end

  # A module compiled from the library's own source, not a test calendar.
  defp library_module?(module) do
    module.module_info(:compile)[:source]
    |> to_string()
    |> Path.relative_to_cwd()
    |> String.starts_with?("lib/")
  end
end
