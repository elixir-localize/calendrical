defmodule Calendrical.LocalizePeriodsTest do
  @moduledoc """
  Localize counts the periods between two dates by asking the dates'
  calendar: the years, quarters and months of a relative time and the years,
  months and days of a duration come from the calendar's `diff/3` and
  `shift/6`, and two dates are ordered by its days. Localize cannot load
  Calendrical, so its counting in Calendrical's calendars is held to the
  calendars' own answers here.

  Neither oracle uses Localize's arithmetic. A relative time is checked by
  walking the days between the two dates and counting the times the
  calendar's own answer for a day changes: its year, its quarter of the year
  and its month of the year. A duration is checked with `Date.shift/2`, the
  calendar's own `shift_date/4`: added to the earlier date it is the later,
  and a year or a month more would pass it.

  """

  use ExUnit.Case, async: true

  @calendars [
    Calendrical.Gregorian,
    Calendrical.Julian,
    Calendrical.Julian.March1,
    Calendrical.Julian.March25,
    Calendrical.Julian.Sept1,
    Calendrical.Julian.Dec25,
    Calendrical.Hebrew,
    Calendrical.Islamic.Civil,
    Calendrical.Coptic,
    Calendrical.Japanese,
    Calendrical.ISOWeek,
    Calendrical.NRF
  ]

  # Calendars whose months are astronomy, and slow to count: they run with
  # `--include full`, as CI does.
  @astronomical [Calendrical.Persian, Calendrical.Chinese]

  # The Julian calendar has no year 0, and its variants turn the year on
  # other days than 1 January, so their years are counted around 1 BC too.
  # Sweden's transitional calendar is the Julian calendar outside 1700 to
  # 1712.
  @julian [
    Calendrical.Julian,
    Calendrical.Julian.March1,
    Calendrical.Julian.March25,
    Calendrical.Julian.Sept1,
    Calendrical.Julian.Dec25,
    Calendrical.Reform.Sweden.Transitional
  ]

  @gaps [-800, -400, -366, -365, -92, -62, -31, -30, -1, 0, 1, 27, 28, 29, 30, 31, 32] ++
          [59, 61, 91, 180, 354, 355, 365, 366, 384, 400, 800]

  @units [:year, :quarter, :month, :week]

  describe "a relative time counts the calendar's own periods" do
    test "between 2023 and 2027 in every kind of calendar" do
      for calendar <- @calendars do
        assert match?([], mismatches(calendar, ~D[2023-01-01], ~D[2027-12-31], 61)),
               inspect(calendar)
      end
    end

    @tag :full
    test "between 2023 and 2027 in the astronomical calendars" do
      for calendar <- @astronomical do
        assert match?([], mismatches(calendar, ~D[2023-01-01], ~D[2027-12-31], 61)),
               inspect(calendar)
      end
    end

    test "across 1 BC and AD 1 in the Julian calendars, which have no year 0" do
      for calendar <- @julian do
        assert match?([], mismatches(calendar, ~D[-0001-06-01], ~D[0002-06-30], 37)),
               inspect(calendar)
      end
    end

    # A year reckoned from 25 March counts thirteen months: its month
    # 10 is the Julian December and its month 11 the Julian January,
    # and its month 13 day 24 is the day before the next year's first.
    # Its two parts of March are one month, the month the year turns in:
    # 24 and 25 March are in this month, the next year and the next
    # quarter.
    test "where a year turns after its first month, and within one" do
      calendar = Calendrical.Julian.March25
      december = Date.new!(2022, 10, 31, calendar)
      january = Date.new!(2022, 11, 1, calendar)
      last_day = Date.new!(2022, 13, 24, calendar)
      new_year = Date.new!(2023, 1, 1, calendar)

      assert Date.diff(january, december) == 1
      assert Date.diff(new_year, last_day) == 1

      for {relative, relative_to, unit, expected} <- [
            {january, december, nil, "tomorrow"},
            {january, december, :month, "next month"},
            {january, december, :year, "this year"},
            {december, january, nil, "yesterday"},
            {december, january, :month, "last month"},
            {new_year, last_day, nil, "tomorrow"},
            {new_year, last_day, :month, "this month"},
            {new_year, last_day, :quarter, "next quarter"},
            {new_year, last_day, :year, "next year"},
            {last_day, new_year, :year, "last year"}
          ] do
        assert Localize.DateTime.Relative.to_string(relative,
                 relative_to: relative_to,
                 unit: unit,
                 locale: :en
               ) == {:ok, expected},
               "#{inspect(relative)} against #{inspect(relative_to)} in #{inspect(unit)}"
      end
    end
  end

  describe "a duration is counted by the calendar" do
    test "added to the earlier date it is the later, with the most of each unit" do
      for calendar <- @calendars, do: assert_durations_add_back(calendar)
    end

    @tag :full
    test "added to the earlier date it is the later in the astronomical calendars" do
      for calendar <- @astronomical, do: assert_durations_add_back(calendar)
    end

    # The year 2022 of a calendar reckoned from 25 March runs from 25
    # March 2022, its month 1 day 1, to 24 March 2023, its month 13 day
    # 24: eleven months to 25 February and 27 days, 2023 being no leap
    # year, and one day more turns the year.
    test "across the turn of a year of thirteen counted months" do
      calendar = Calendrical.Julian.March25

      assert {:ok, %{year: 0, month: 0, day: 1}} =
               Localize.Duration.new(
                 Date.new!(2022, 13, 24, calendar),
                 Date.new!(2023, 1, 1, calendar)
               )

      assert {:ok, %{year: 0, month: 11, day: 27}} =
               Localize.Duration.new(
                 Date.new!(2022, 1, 1, calendar),
                 Date.new!(2022, 13, 24, calendar)
               )

      assert {:error, %ArgumentError{}} =
               Localize.Duration.new(
                 Date.new!(2023, 1, 1, calendar),
                 Date.new!(2022, 13, 24, calendar)
               )
    end

    # Two date-times in time zones are two moments, measured where the
    # earlier is: noon UTC on 9 March 2024 to 11:00 in New York on 10 April
    # 2025, which is 15:00 UTC. The years, months and days are the calendar's
    # own to noon UTC that day, as `Date.shift/2` adds them, and three hours
    # pass after it.
    test "between two date-times in time zones, in the calendar's own periods" do
      from = ~U[2024-03-09 12:00:00Z]
      to = DateTime.new!(~D[2025-04-10], ~T[11:00:00], "America/New_York")

      assert DateTime.shift_zone!(to, "Etc/UTC") == ~U[2025-04-10 15:00:00Z]

      for calendar <- [
            Calendrical.Gregorian,
            Calendrical.Julian,
            Calendrical.Julian.March25,
            Calendrical.Hebrew,
            Calendrical.Coptic,
            Calendrical.Islamic.Civil,
            Calendrical.ISOWeek
          ] do
        from_date = Date.convert!(~D[2024-03-09], calendar)
        to_date = Date.convert!(~D[2025-04-10], calendar)

        assert {:ok, duration} =
                 Localize.Duration.new(
                   DateTime.convert!(from, calendar),
                   DateTime.convert!(to, calendar)
                 ),
               inspect(calendar)

        %{year: years, month: months, day: days} = duration

        assert Date.shift(from_date, year: years, month: months, day: days) == to_date,
               "#{inspect(calendar)}: #{inspect({years, months, days})}"

        assert {duration.hour, duration.minute, duration.second} == {3, 0, 0}, inspect(calendar)
      end
    end

    # A calendar of weeks keeps its week in the year reached, so a year on
    # from week 53 is week 52, and counts its months on from there, where
    # twelve months on from week 53 is the last day of the month: the two
    # are different days. A duration is the span the calendar's own shifting
    # adds, so a year on from Monday of 2026's week 53 is a year and no more.
    test "from week 53 of a calendar of weeks" do
      week_53 = ~D[2026-W53-1 Calendrical.ISOWeek]

      assert Date.shift(week_53, year: 1) == ~D[2027-W52-1 Calendrical.ISOWeek]
      assert Date.shift(week_53, month: 12) == ~D[2027-W52-7 Calendrical.ISOWeek]

      assert {:ok, %{year: 1, month: 0, day: 0}} =
               Localize.Duration.new(week_53, ~D[2027-W52-1 Calendrical.ISOWeek])

      for {calendar, days} <- [
            {Calendrical.ISOWeek, Date.range(~D[2026-12-28], ~D[2027-01-03])},
            {Calendrical.ISOWeek, Date.range(~D[2020-12-28], ~D[2021-01-03])},
            {Calendrical.NRF, Date.range(~D[2024-01-28], ~D[2024-02-03])}
          ] do
        assert Enum.all?(days, &(week_of_year(&1, calendar) == 53)), inspect(calendar)
        assert_durations_add_back(calendar, days)
      end
    end

    # A calendar of weeks' months are its periods of weeks, and a Hebrew leap
    # year has thirteen months: neither is twelve months of the month field.
    test "in a calendar of weeks and across a Hebrew leap year" do
      week = ~D[2026-W25-2 Calendrical.ISOWeek]

      assert {:ok, %{year: 1, month: 0, day: 0}} =
               Localize.Duration.new(week, ~D[2027-W25-2 Calendrical.ISOWeek])

      # 5784 is a leap year of thirteen months, so 1 Tishri 5784 to 1 Tishri
      # 5785 is a year, and to the day before it twelve months and 28 days:
      # Elul, the month before Tishri, has 29.
      tishri = Date.new!(5784, 1, 1, Calendrical.Hebrew)
      next_tishri = Date.new!(5785, 1, 1, Calendrical.Hebrew)

      assert Calendrical.Hebrew.months_in_year(5784) == 13
      assert {:ok, %{year: 1, month: 0, day: 0}} = Localize.Duration.new(tishri, next_tishri)

      assert {:ok, %{year: 0, month: 12, day: 28}} =
               Localize.Duration.new(tishri, Date.add(next_tishri, -1))
    end
  end

  # Every duration between two dates of the calendar has no negative part,
  # is the span `Date.shift/2` adds to the earlier date to reach the later,
  # and holds the most years, and then the most months, that do not pass it.
  defp assert_durations_add_back(
         calendar,
         from_days \\ Enum.take_every(Date.range(~D[2023-01-01], ~D[2026-12-31]), 61)
       ) do
    for from_iso <- from_days,
        gap <- @gaps,
        gap >= 0 do
      from = Date.convert!(from_iso, calendar)
      to = Date.convert!(Date.add(from_iso, gap), calendar)

      assert {:ok, duration} = Localize.Duration.new(from, to),
             "#{inspect(from)} to #{inspect(to)}"

      %{year: years, month: months, day: days} = duration

      assert years >= 0 and months >= 0 and days >= 0,
             "#{inspect(from)} to #{inspect(to)}: #{inspect({years, months, days})}"

      assert Date.shift(from, year: years, month: months, day: days) == to,
             "#{inspect(from)} to #{inspect(to)}: #{inspect({years, months, days})}"

      assert Date.diff(Date.shift(from, year: years + 1), to) > 0,
             "#{inspect(from)} to #{inspect(to)}: another year fits"

      assert Date.diff(Date.shift(from, year: years, month: months + 1), to) > 0,
             "#{inspect(from)} to #{inspect(to)}: another month fits"
    end
  end

  # The pairs of dates whose relative time, in years, quarters, months and
  # weeks, is not the count of the calendar's own periods between them.
  defp mismatches(calendar, first, last, step) do
    days = answers(calendar, Date.add(first, -801), Date.add(last, 801))

    for from_iso <- Enum.take_every(Date.range(first, last), step),
        gap <- @gaps,
        to_iso = Date.add(from_iso, gap),
        {from, from_counts} = Map.fetch!(days, from_iso),
        {to, to_counts} = Map.fetch!(days, to_iso),
        unit <- @units,
        count = Map.fetch!(to_counts, unit) - Map.fetch!(from_counts, unit),
        expected = Localize.DateTime.Relative.to_string(count, unit: unit, locale: :en),
        actual =
          Localize.DateTime.Relative.to_string(to, relative_to: from, unit: unit, locale: :en),
        actual != expected do
      {from, to, unit, expected, actual}
    end
  end

  # A month is the month that names a date, its `cardinal_month/1` of its
  # month of the year: a Julian year-start variant counts thirteen months a
  # year, its March in two, and names twelve, and the two parts of its March
  # are one month.
  defp month_position(calendar, date) do
    calendar.cardinal_month(calendar.month_of_year(date.year, date.month, date.day))
  end

  # The week of its year a day is in, in a calendar.
  defp week_of_year(date, calendar) do
    {_year, week} =
      date
      |> Date.convert!(calendar)
      |> Calendrical.week_of_year()

    week
  end

  # Every day of a span in the calendar, with the number of times each of
  # the calendar's answers has changed since the span's first day. A week
  # turns on Sunday, the first day of the week in `en` (CLDR's weekData).
  defp answers(calendar, first, last) do
    {rows, _previous} =
      Enum.map_reduce(Date.range(first, last), nil, fn iso, previous ->
        date = Date.convert!(iso, calendar)

        answers = %{
          year: date.year,
          quarter: Date.quarter_of_year(date),
          month: month_position(calendar, date),
          week: Date.day_of_week(iso, :sunday) == 1
        }

        counts =
          case previous do
            nil ->
              %{year: 0, quarter: 0, month: 0, week: 0}

            {earlier, counts} ->
              %{
                year: counts.year + changed(answers.year, earlier.year),
                quarter: counts.quarter + changed(answers.quarter, earlier.quarter),
                month: counts.month + changed(answers.month, earlier.month),
                week:
                  counts.week +
                    if answers.week do
                      1
                    else
                      0
                    end
              }
          end

        {{iso, {date, counts}}, {answers, counts}}
      end)

    Map.new(rows)
  end

  defp changed(answer, answer) do
    0
  end

  defp changed(_answer, _earlier) do
    1
  end
end
