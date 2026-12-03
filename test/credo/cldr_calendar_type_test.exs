Code.require_file("../../.credo/checks/cldr_calendar_type.ex", __DIR__)

defmodule Calendrical.Credo.CldrCalendarTypeTest do
  use Credo.Test.Case

  alias Calendrical.Credo.CldrCalendarType

  setup_all do
    {:ok, _applications} = Application.ensure_all_started(:credo)
    :ok
  end

  defp issues(body) do
    "defmodule Sample do\n#{body}\nend\n"
    |> to_source_file()
    |> run_check(CldrCalendarType)
  end

  describe "reports a literal in a calendar slot" do
    test "a calendar: option or field" do
      assert_issue(issues("def a, do: Calendrical.parse(\"2024\", calendar: :gregorian)"))
      assert_issue(issues("def a, do: Calendrical.Format.month(2024, 3, calendar: \"hebrew\")"))
      assert_issue(issues("def a, do: %{year: 2024, calendar: :bogus}"))
    end

    test "the default of a calendar argument" do
      assert_issue(issues("def eras(locale, calendar \\\\ :gregorian), do: {locale, calendar}"))

      assert_issue(
        issues("def a(year, calendar \\\\ \"gregory\") when is_integer(year), do: year")
      )
    end
  end

  describe "reports a calendar name given as an argument" do
    test "a CLDR calendar type, as an atom or a string" do
      assert_issue(issues("def a, do: Calendrical.eras(:en, :gregorian)"))
      assert_issue(issues("def a, do: Calendrical.Interval.year(2024, :hebrew)"))
      assert_issue(issues("def a, do: month_names(:persian)"))
      assert_issue(issues("def a, do: Calendrical.months(:en, \"islamic-umalqura\")"))
      assert_issue(issues("def a, do: Calendrical.months(:en, \"gregory\")"))
    end

    test "a calendar Calendrical adds to CLDR's" do
      assert_issue(
        issues("def a, do: Calendrical.date_from_tuple({1700, 1, 1}, :julian_march25)")
      )

      assert_issue(
        issues("def a, do: Calendrical.date_from_tuple({1700, 1, 1}, \"julian-march25\")")
      )
    end

    test "in an iex> example of a doc" do
      assert_issue(
        issues("""
        @doc \"\"\"
        A function.

            iex> Calendrical.eras(:en, :gregorian)

        \"\"\"
        def a do
          1
        end
        """)
      )
    end

    test "one issue for each name" do
      assert length(issues("def a, do: f(:gregorian, :hebrew, \"persian\")")) == 3
    end
  end

  describe "does not report" do
    test "a calendar module" do
      refute_issues(issues("def a, do: Calendrical.eras(:en, Calendrical.Gregorian)"))
      refute_issues(issues("def a, do: Calendrical.parse(\"2024\", calendar: Calendar.ISO)"))
      refute_issues(issues("def a(calendar \\\\ Calendrical.Gregorian), do: calendar"))
    end

    test "an atom that names no calendar" do
      refute_issues(issues("def a, do: Calendrical.localize(date(), :month, style: :wide)"))
      refute_issues(issues("def a, do: f(:ok, \"text\", nil, true)"))
    end

    test "the resolver of a -u-ca- or IXDTF calendar name, and its table" do
      refute_issues(issues("def a, do: Calendrical.calendar_from_cldr_calendar_type(:gregorian)"))
      refute_issues(issues("def a, do: Calendrical.additional_calendars()[:julian_march25]"))

      refute_issues(
        issues("def calendar_module(:iso8601), do: Map.fetch!(additional_calendars(), :iso8601)")
      )

      refute_issues(issues("defp additional_calendar(name), do: Map.fetch(table(), :vietnamese)"))
    end

    test "a calendar's declaration of the CLDR data it names its fields from" do
      refute_issues(issues("def a(o), do: Keyword.get(o, :cldr_calendar_type, :gregorian)"))
      refute_issues(issues("def a(f), do: Map.get(f, :era_calendar_type, :japanese)"))
      refute_issues(issues("use Calendrical.Calendar, cldr_calendar_type: :gregorian"))
    end

    test "a pattern in a function head" do
      refute_issues(issues("def a(:gregorian), do: 1"))
    end

    test "the binding of an exception" do
      refute_issues(issues("def a, do: %Localize.UnknownCalendarError{calendar: :bogus}"))

      refute_issues(
        issues("def a, do: Localize.UnknownCalendarError.exception(calendar: :gregorian)")
      )

      refute_issues(
        issues("def a, do: raise Localize.UnknownCalendarError, calendar: :gregorian")
      )
    end
  end
end
