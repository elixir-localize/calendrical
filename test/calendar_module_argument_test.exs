defmodule Calendrical.CalendarModuleArgumentTest do
  # A calendar a caller supplies is a calendar module, never a CLDR calendar
  # type: each public function that takes one refuses a type with an error,
  # and the names Calendrical reads from Localize come from the calendar
  # module that governs the date.
  use ExUnit.Case, async: true

  @not_calendars [:gregorian, :hebrew, :persian, "gregorian", "hebrew", Enum, nil]

  describe "a CLDR calendar type is refused" do
    test "by the name data functions" do
      functions = [
        &Calendrical.eras/2,
        &Calendrical.months/2,
        &Calendrical.days/2,
        &Calendrical.quarters/2,
        &Calendrical.day_periods/2,
        &Calendrical.cyclic_years/2,
        &Calendrical.month_patterns/2
      ]

      for function <- functions, calendar <- @not_calendars do
        assert {:error, %Calendrical.InvalidCalendarModuleError{}} = function.(:en, calendar),
               "#{inspect(function)} with #{inspect(calendar)}"
      end
    end

    test "by traditional_months/1, for a map whose calendar is a CLDR type" do
      # A map with no calendar, or `calendar: nil`, is in the default
      # calendar, as every function of a date map reads it.
      for calendar <- @not_calendars, not is_nil(calendar) do
        assert {:error, %Calendrical.InvalidCalendarModuleError{}} =
                 Calendrical.traditional_months(%{year: 2024, calendar: calendar})
      end
    end

    test "by month_names/2" do
      for calendar <- @not_calendars do
        assert {:error, %Calendrical.InvalidCalendarModuleError{}} =
                 Calendrical.month_names(calendar)
      end
    end

    test "by strftime_options!/1, which raises" do
      for calendar <- @not_calendars do
        assert_raise Calendrical.InvalidCalendarModuleError, fn ->
          Calendrical.strftime_options!(calendar: calendar)
        end
      end
    end

    test "by localize/3's :calendar option for day periods" do
      for calendar <- @not_calendars do
        assert {:error, %Calendrical.InvalidCalendarModuleError{}} =
                 Calendrical.localize(:am, :day_periods, calendar: calendar)
      end

      assert Calendrical.localize(:am, :day_periods, calendar: Calendrical.Hebrew) ==
               %{default: "AM", variant: "am"}
    end

    test "while a calendar module of the same type is accepted" do
      assert {:ok, hebrew} = Calendrical.months(:en, Calendrical.Hebrew)
      assert get_in(hebrew, [:format, :wide, 1]) == "Tishri"

      assert {:ok, persian} = Calendrical.eras(:en, Calendrical.Persian)
      assert get_in(persian, [:abbreviated, 0]) == "AP"
    end
  end

  describe "the calendar that names a date" do
    test "is the member of a composite calendar in effect on the date" do
      # Japan's lunisolar months before 1873 are named from the Chinese
      # calendar, and its Gregorian months after from the Japanese.
      lunisolar = Date.convert!(~D[1870-03-01], Calendrical.Reform.Japan)
      gregorian = ~D[1900-03-01 Calendrical.Reform.Japan]

      assert Calendrical.localize(lunisolar, :month, style: :wide, locale: :en) ==
               Calendrical.localize(
                 Date.convert!(lunisolar, Calendrical.LunarJapanese),
                 :month,
                 style: :wide,
                 locale: :en
               )

      assert Calendrical.localize(gregorian, :month, style: :wide, locale: :en) == "March"
    end

    test "names its era from the calendar's own era names" do
      bangla = Date.convert!(~D[2025-07-03], Calendrical.Bangla)

      assert Calendrical.localize(bangla, :era, style: :abbreviated, locale: :en) == "BS"
      assert Calendrical.localize(bangla, :era, style: :wide, locale: :bn) == "বঙ্গাব্দ"
    end
  end

  describe "the HTML formatter" do
    test "captions a month that a calendar reform began after its first day" do
      # Russia moved to the Gregorian calendar after 31 January 1918, so its
      # February 1918 begins on the 14th.
      {:ok, russia} = Calendrical.Reform.calendar_for(:RU)

      assert %Date.Range{first: ~D[1918-02-14 Calendrical.Reform.RU]} = russia.month(1918, 2)

      html = Calendrical.Format.month(1918, 2, calendar: russia, locale: :en)
      assert is_binary(html)
      assert html =~ "February 1918"
    end
  end

  describe "a reform's territory" do
    test "is read from a language tag" do
      {:ok, tag} = Localize.validate_locale("en-GB")
      assert Calendrical.Reform.calendar_for(tag) == Calendrical.Reform.calendar_for(:GB)
    end
  end
end
