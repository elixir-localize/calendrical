defmodule Calendrical.Era do
  @moduledoc """
  Era arithmetic for CLDR calendars.

  These functions are the implementation behind every calendar's
  callbacks, and are internals. Each takes the calendar module whose
  callback calls it, as that calendar passes itself, and does not check
  it. Ask the calendar's own callback, or a `Calendrical` function of a
  date, which reads the calendar from the date, instead.

  Era definitions come from the [era data in CLDR](https://github.com/unicode-org/cldr/blob/main/common/supplemental/supplementalData.xml) as Localize publishes it, where every era boundary is a proleptic Gregorian date. CLDR 49 carries the Japanese eras from Meiji onwards only; Localize supplies the earlier ones from its curated set, converted from their lunisolar proclamation dates. The boundaries for every CLDR calendar type are resolved to ISO day counts once, when `Calendrical.Supervisor` starts, and kept in `:persistent_term`, so lookups are lock-free and copy-free with no compile-time code generation and no call writes there. Without the supervisor each lookup resolves them again and keeps nothing.

  Two year-numbering styles cover all CLDR calendars:

  * Most calendars number their years from the epoch of their primary era, so the year of era is the calendar year itself (`{year, era}`). Years at or before zero belong to a "before" era when CLDR defines one (BCE, before ROC, before Hijra) and count backwards: year 0 is year 1 of that era.

  * The Japanese calendar numbers years in Gregorian years while eras begin mid-year, so the era is selected by the date and the year of era is counted from each era's first Gregorian year.

  A before era's days count back from its last day, as `Calendar.ISO` counts the days before the common era. A date before a calendar's first era, which TR35 gives no era, belongs to the first era counted back from its start: the year before its first is year 0, as ICU numbers the Japanese years before Taika, and the day before its first is day 0.

  A calendar of one era with no before era, such as the Buddhist, Persian and Indian calendars, numbers the years before its year 1 as 0, -1 and so on in that era, as ICU does, where `Calendar.ISO` counts them in a second era.

  """

  @typedoc "A CLDR calendar type, such as `:gregorian` or `:persian`."
  @type cldr_calendar_type :: atom()

  # The sexagenary cycle began in a Gregorian year 4 of the cycle, so a
  # related Gregorian year is 4 ahead of its place in the cycle.
  @sexagenary_offset 4

  @typedoc "A calendar module."
  @type calendar :: module()

  # The Japanese calendar numbers years in Gregorian years while
  # its eras begin mid-year.
  @gregorian_offset_types [:japanese]

  @doc """
  Returns the year of era and era of a year of a calendar: of its first
  day, by the era calendar its `info/0` names and its year-zero rule.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module.

  * `year` is a year of the calendar.

  ### Returns

  * `{year_of_era, era}`, or `{:error, %Calendrical.InvalidDateError{}}` for a year the
    calendar does not have, or `{:error, Calendrical.MissingFieldsError.t()}`
    for no year.

  ### Examples

      iex> Calendrical.Era.year_of_era(Calendrical.Gregorian, -1)
      {2, 0}

      iex> Calendrical.Era.year_of_era(Calendrical.Julian, -1)
      {1, 0}

  """
  @spec year_of_era(calendar, Calendar.year()) ::
          {Calendar.year(), Calendar.era()} | {:error, Exception.t()}
  def year_of_era(calendar, year) when is_integer(year) do
    with %Date.Range{first: %Date{year: y, month: m, day: d}} <-
           Calendrical.Period.year(calendar, year) do
      calendar.year_of_era(y, m, d)
    end
  end

  def year_of_era(calendar, year) do
    missing_or_invalid(calendar, "year_of_era", year: year)
  end

  @doc """
  Returns the year of era and era of a date of a calendar, as the
  calendar answers them: by its own `year_of_era/3` where it defines
  one, and otherwise by the era calendar its `info/0` names (the
  member's, in a composite calendar) and its year-zero rule. A date with
  no month or day is taken on the first day of its year.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module.

  * `year`, `month` and `day` are a date of the calendar.

  ### Returns

  * `{year_of_era, era}`, or `{:error, %Calendrical.InvalidDateError{}}` for a date the
    calendar does not have, or `{:error, Calendrical.MissingFieldsError.t()}`
    for no year.

  ### Examples

      iex> Calendrical.Era.year_of_era(Calendrical.Japanese, 2025, 6, 1)
      {7, 236}

      iex> Calendrical.Era.year_of_era(Calendrical.Gregorian, 2025, nil, nil)
      {2025, 1}

  """
  @spec year_of_era(calendar, Calendar.year(), Calendar.month() | nil, Calendar.day() | nil) ::
          {Calendar.year(), Calendar.era()} | {:error, Exception.t()}
  def year_of_era(calendar, year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    calendar.year_of_era(year, month, day)
  end

  def year_of_era(calendar, year, month, day) do
    default_year_of_era(calendar, year, month, day)
  end

  @doc false
  # The year of era a calendar answers where it defines no `year_of_era/3`
  # of its own: by the era calendar its `info/0` names (the member's, in a
  # composite calendar) and its year-zero rule. Every maker generates
  # `year_of_era/3` as a call to this, so it must not ask the calendar.
  @spec default_year_of_era(
          calendar,
          Calendar.year(),
          Calendar.month() | nil,
          Calendar.day() | nil
        ) ::
          {Calendar.year(), Calendar.era()} | {:error, Exception.t()}
  def default_year_of_era(calendar, year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    case Calendrical.Info.in_effect(calendar, year, month, day) do
      ^calendar -> year_of_era_in(calendar, year, month, day)
      member -> member.year_of_era(year, month, day)
    end
  end

  def default_year_of_era(calendar, year, month, day) when is_integer(year) do
    if is_nil(month) or is_nil(day) do
      year_of_era(calendar, year)
    else
      invalid_date(calendar, {year, month, day})
    end
  end

  def default_year_of_era(calendar, year, _month, _day) do
    missing_or_invalid(calendar, "year_of_era", year: year)
  end

  @doc """
  Returns the day of era and era of a date of a calendar, as the
  calendar answers them: by its own `day_of_era/3` where it defines one,
  and otherwise by the era calendar its `info/0` names (the member's, in
  a composite calendar).

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module.

  * `year`, `month` and `day` are a date of the calendar.

  ### Returns

  * `{day_of_era, era}`, or `{:error, %Calendrical.InvalidDateError{}}` for a date the
    calendar does not have, or `{:error, Calendrical.MissingFieldsError.t()}`
    for a missing field.

  ### Examples

      iex> Calendrical.Era.day_of_era(Calendrical.Gregorian, 1, 1, 1)
      {1, 1}

      iex> Calendrical.Era.day_of_era(Calendrical.Japanese, 2019, 5, 1)
      {1, 236}

  """
  @spec day_of_era(calendar, Calendar.year(), Calendar.month(), Calendar.day()) ::
          {integer(), Calendar.era()} | {:error, Exception.t()}
  def day_of_era(calendar, year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    calendar.day_of_era(year, month, day)
  end

  def day_of_era(calendar, year, month, day) do
    missing_or_invalid(calendar, "day_of_era", year: year, month: month, day: day)
  end

  @doc false
  # The day of era a calendar answers where it defines no `day_of_era/3`
  # of its own: by the era calendar its `info/0` names (the member's, in a
  # composite calendar). Every maker generates `day_of_era/3` as a call to
  # this, so it must not ask the calendar.
  @spec default_day_of_era(calendar, Calendar.year(), Calendar.month(), Calendar.day()) ::
          {integer(), Calendar.era()} | {:error, Exception.t()}
  def default_day_of_era(calendar, year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    case Calendrical.Info.in_effect(calendar, year, month, day) do
      ^calendar -> day_of_era_in(calendar, year, month, day)
      member -> member.day_of_era(year, month, day)
    end
  end

  def default_day_of_era(calendar, year, month, day) do
    missing_or_invalid(calendar, "day_of_era", year: year, month: month, day: day)
  end

  @doc """
  Returns the extended year of a date: its year, numbered without a gap
  at 0 in a calendar that has no year 0, so 1 BC is 0 and 2 BC -1.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module.

  * `year`, `month` and `day` are a date of the calendar.

  ### Returns

  * An integer, or

  * `{:error, %Calendrical.InvalidDateError{}}` for a date the calendar does not have, or

  * `{:error, %Calendrical.MissingFieldsError{}}` for no year.

  ### Examples

      iex> Calendrical.Era.extended_year(Calendrical.Gregorian, -1, 1, 1)
      -1

      iex> Calendrical.Era.extended_year(Calendrical.Julian, -1, 1, 1)
      0

  """
  @spec extended_year(calendar, Calendar.year(), Calendar.month(), Calendar.day()) ::
          integer() | {:error, Exception.t()}
  def extended_year(calendar, year, month, day) when is_integer(year) do
    with :ok <- date_or_year(calendar, year, month, day) do
      info = Calendrical.Info.in_effect(calendar, year, month, day).info()

      if year < 0 and not info.year_zero? do
        year + 1
      else
        year
      end
    end
  end

  def extended_year(calendar, year, _month, _day) do
    missing_or_invalid(calendar, "extended_year", year: year)
  end

  @doc """
  Returns the related Gregorian year of a date: the Gregorian year its
  calendar year begins in, as TR35 defines it, the same for every date of
  the year.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module.

  * `year`, `month` and `day` are a date of the calendar.

  ### Returns

  * An integer, or `{:error, %Calendrical.InvalidDateError{}}` for a year the calendar does
    not have, or `{:error, Calendrical.MissingFieldsError.t()}` for no year.

  ### Examples

      iex> Calendrical.Era.related_gregorian_year(Calendrical.Hebrew, 5786, 1, 1)
      2025

      iex> Calendrical.Era.related_gregorian_year(Calendrical.Gregorian, 2026, 6, 1)
      2026

  """
  @spec related_gregorian_year(calendar, Calendar.year(), Calendar.month(), Calendar.day()) ::
          integer() | {:error, Exception.t()}
  def related_gregorian_year(calendar, year, month, day) when is_integer(year) do
    with :ok <- date_or_year(calendar, year, month, day),
         %Date.Range{first: first} <- Calendrical.Period.year(calendar, year) do
      first |> Date.to_gregorian_days() |> Calendar.ISO.date_from_iso_days() |> elem(0)
    end
  end

  def related_gregorian_year(calendar, year, _month, _day) do
    missing_or_invalid(calendar, "related_gregorian_year", year: year)
  end

  @doc """
  Returns the cyclic year of a date: its place in the cycle its calendar's
  `info/0` names, reckoned as the East Asian sexagenary cycle is from the
  related Gregorian year, or its year in a calendar whose years run in no
  cycle.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module.

  * `year`, `month` and `day` are a date of the calendar.

  ### Returns

  * An integer, or `{:error, %Calendrical.InvalidDateError{}}` for a year the calendar does
    not have, or `{:error, Calendrical.MissingFieldsError.t()}` for no year.

  ### Examples

      iex> Calendrical.Era.cyclic_year(Calendrical.Chinese, 4662, 1, 1)
      42

      iex> Calendrical.Era.cyclic_year(Calendrical.Gregorian, 2026, 1, 1)
      2026

  """
  @spec cyclic_year(calendar, Calendar.year(), Calendar.month(), Calendar.day()) ::
          integer() | {:error, Exception.t()}
  def cyclic_year(calendar, year, month, day) when is_integer(year) do
    with :ok <- date_or_year(calendar, year, month, day) do
      cyclic_year_in(calendar, year, month, day)
    end
  end

  def cyclic_year(calendar, year, _month, _day) do
    missing_or_invalid(calendar, "cyclic_year", year: year)
  end

  defp cyclic_year_in(calendar, year, month, day) do
    case Calendrical.Info.in_effect(calendar, year, month, day).info().year_cycle do
      nil ->
        year

      cycle ->
        with related when is_integer(related) <-
               related_gregorian_year(calendar, year, month, day) do
          Integer.mod(related - @sexagenary_offset, cycle) + 1
        end
    end
  end

  # A question about a year is answered for a date the calendar has and
  # for a date with no month or day, and is a `Calendrical.InvalidDateError`
  # for a date it does not have.
  defp date_or_year(calendar, year, month, day) do
    cond do
      is_nil(month) or is_nil(day) -> :ok
      Calendrical.Month.day_in_month?(calendar, year, month, day) -> :ok
      true -> invalid_date(calendar, {year, month, day})
    end
  end

  # The year of era of a date of this calendar itself: of the date, or of
  # the first day of its month for a day the month reaches but does not
  # have, as a question that needs no day is answered.
  defp year_of_era_in(calendar, year, month, day) do
    case first_day_reached(calendar, year, month, day) do
      {:ok, date} -> year_of_era_on(calendar, date, year)
      error -> error
    end
  end

  defp day_of_era_in(calendar, year, month, day) do
    if calendar.valid_date?(year, month, day) do
      info = calendar.info()
      era_day(info.era_calendar_type, calendar.date_to_iso_days(year, month, day))
    else
      invalid_date(calendar, {year, month, day})
    end
  end

  # The date itself where the calendar has it, the first day of its month
  # where the month reaches the day, and an error otherwise.
  defp first_day_reached(calendar, year, month, day) do
    cond do
      calendar.valid_date?(year, month, day) ->
        {:ok, Date.new!(year, month, day, calendar)}

      Calendrical.Month.day_in_month?(calendar, year, month, day) ->
        {:ok, Calendrical.Period.month(calendar, year, month).first}

      true ->
        invalid_date(calendar, {year, month, day})
    end
  end

  # The year of era of a year on a day of it, by the era calendar and the
  # year-zero rule of the calendar in effect on that day.
  defp year_of_era_on(calendar, %Date{year: y, month: m, day: d} = date, year) do
    info = Calendrical.Info.in_effect(calendar, y, m, d).info()
    era_year(info.era_calendar_type, Date.to_gregorian_days(date), year, info.year_zero?)
  end

  # A field that is missing is a missing field; one that is no integer
  # is no date's.
  defp missing_or_invalid(calendar, function, fields) do
    if Enum.any?(fields, fn {_field, value} -> is_nil(value) end) do
      {:error, Calendrical.MissingFieldsError.exception(function: function, fields: fields)}
    else
      invalid_date(calendar, fields)
    end
  end

  defp invalid_date(calendar, value) do
    {:error, Calendrical.InvalidDateError.exception(calendar: calendar, value: value)}
  end

  @doc """
  Returns the year of era and era number of a day of a calendar, by
  the era calendar and year-zero rule of its `info/0`.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module, the calendar whose callback asks.

  * `iso_days` is the date as a count of days since the
    proleptic ISO epoch.

  * `year` is the year of the date in the calendar's own
    numbering.

  ### Returns

  * A two-tuple `{year_of_era, era}`, or

  * `{:error, exception}` for an `iso_days` or `year` that is not an
    integer.

  ### Examples

      iex> iso_days = Date.to_gregorian_days(~D[2019-05-01])
      iex> Calendrical.Era.year_of_era(Calendrical.Japanese, iso_days, 2019)
      {1, 236}

      iex> Calendrical.Era.year_of_era(Calendrical.Persian, 0, 1405)
      {1405, 0}

      # Taika, the first Japanese era, began in 645
      iex> iso_days = Date.to_gregorian_days(~D[0600-01-01])
      iex> Calendrical.Era.year_of_era(Calendrical.Japanese, iso_days, 600)
      {-44, 0}

  """
  @spec year_of_era(calendar, integer(), Calendar.year()) ::
          {Calendar.year(), Calendar.era()} | {:error, Exception.t()}
  def year_of_era(calendar, iso_days, year) when is_integer(iso_days) and is_integer(year) do
    info = calendar.info()
    era_year(info.era_calendar_type, iso_days, year, info.year_zero?)
  end

  def year_of_era(calendar, iso_days, year) do
    missing_or_invalid(calendar, "year_of_era", iso_days: iso_days, year: year)
  end

  @doc """
  Returns the day of era and era number of a day of a calendar, by the
  era calendar of its `info/0`.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  ### Arguments

  * `calendar` is a calendar module, the calendar whose callback asks.

  * `iso_days` is the date as a count of days since the
    proleptic ISO epoch.

  ### Returns

  * A two-tuple `{day_of_era, era}` where `day_of_era` counts from
    the era's first day, or back from a before era's last day. A
    date before the first era counts back from its start, so its
    `day_of_era` is 0 or less, or

  * `{:error, exception}` for an `iso_days` that is not an integer.

  ### Examples

      iex> iso_days = Date.to_gregorian_days(~D[2019-05-01])
      iex> Calendrical.Era.day_of_era(Calendrical.Japanese, iso_days)
      {1, 236}

      iex> iso_days = Date.to_gregorian_days(~D[1911-12-31])
      iex> Calendrical.Era.day_of_era(Calendrical.Roc, iso_days)
      {1, 0}

  """
  @spec day_of_era(calendar, integer()) :: {integer(), Calendar.era()} | {:error, Exception.t()}
  def day_of_era(calendar, iso_days) when is_integer(iso_days) do
    era_day(calendar.info().era_calendar_type, iso_days)
  end

  def day_of_era(calendar, iso_days) do
    missing_or_invalid(calendar, "day_of_era", iso_days: iso_days)
  end

  @doc """
  Returns the resolved era data of a calendar: CLDR's eras for the era
  calendar of its `info/0`.

  This is an internal function: a calendar's callback calls it with the
  calendar itself, and it does not check its arguments.

  The data is kept in `:persistent_term` when `Calendrical.Supervisor`
  starts, and worked out on each call without it.

  ### Arguments

  * `calendar` is a calendar module.

  ### Returns

  * A map with the era records (most recent era first), the
    year-numbering mode and the forward and before era numbers.

  ### Examples

      iex> era_data = Calendrical.Era.era_data(Calendrical.Japanese)
      iex> era_data.year_mode
      :gregorian_offset

  """
  @spec era_data(calendar) :: map()
  def era_data(calendar) do
    era_data_of_type(calendar.info().era_calendar_type)
  end

  # The year of era of a day by an era calendar's CLDR data: the
  # calendar's own year where its eras number years from its epoch, and
  # counted from the era's first Gregorian year for the Japanese eras.
  defp era_year(cldr_calendar_type, iso_days, year, year_zero?) do
    era_data = era_data_of_type(cldr_calendar_type)

    case era_data.year_mode do
      :gregorian_offset ->
        case find_era(era_data.records, iso_days) do
          # A lunisolar year that began before its era did is the era's
          # first year.
          {:within, record} when year < record.gregorian_year ->
            {1, record.era}

          {_position, record} ->
            {year - record.gregorian_year + 1, record.era}
        end

      :identity ->
        cond do
          year >= 1 or is_nil(era_data.before_era) -> {year, era_data.forward_era}
          year_zero? -> {1 - year, era_data.before_era}
          true -> {-year, era_data.before_era}
        end
    end
  end

  defp era_day(cldr_calendar_type, iso_days) do
    case find_era(era_data_of_type(cldr_calendar_type).records, iso_days) do
      {_position, %{to: to, era: era}} -> {to - iso_days + 1, era}
      {_position, %{from: from, era: era}} -> {iso_days - from + 1, era}
    end
  end

  @doc false
  # Keeps the era data of every CLDR calendar type with eras in
  # `:persistent_term`, called by `Calendrical.Supervisor` when it starts,
  # so that no call writes there. Keeping an equal value again is a no-op
  # for `:persistent_term`, so a restart costs nothing.
  @spec keep_era_data() :: :ok
  def keep_era_data do
    for {cldr_calendar_type, %{eras: [_ | _]}} <- Localize.SupplementalData.calendars() do
      :persistent_term.put(era_key(cldr_calendar_type), build_era_data(cldr_calendar_type))
    end

    :ok
  end

  # The era data of a CLDR calendar type, as kept when Calendrical started,
  # or worked out afresh where it was not. The type is a calendar's own
  # `era_calendar_type`, never a caller's.
  defp era_data_of_type(cldr_calendar_type) when is_atom(cldr_calendar_type) do
    case :persistent_term.get(era_key(cldr_calendar_type), nil) do
      nil -> build_era_data(cldr_calendar_type)
      era_data -> era_data
    end
  end

  defp era_key(cldr_calendar_type) do
    {__MODULE__, cldr_calendar_type}
  end

  # Scan the records (most recent first) for the era containing
  # `iso_days`. A date before every era belongs to the era that starts
  # first, counted back from its start.
  defp find_era(records, iso_days) do
    case Enum.find(records, &holds?(&1, iso_days)) do
      nil -> {:before, first_era(records)}
      record -> {:within, record}
    end
  end

  defp holds?(%{from: from}, iso_days) do
    iso_days >= from
  end

  defp holds?(%{to: to}, iso_days) do
    iso_days <= to
  end

  defp first_era(records) do
    records
    |> Enum.filter(&is_map_key(&1, :from))
    |> Enum.min_by(& &1.from)
  end

  defp build_era_data(cldr_calendar_type) do
    records =
      cldr_calendar_type
      |> eras_for_calendar()
      |> Enum.reverse()
      |> Enum.map(&era_record/1)

    year_mode =
      if cldr_calendar_type in @gregorian_offset_types do
        :gregorian_offset
      else
        :identity
      end

    forward_era =
      Enum.find_value(records, fn
        %{from: from, era: era} when is_integer(from) -> era
        _other -> nil
      end)

    before_era =
      Enum.find_value(records, fn
        %{to: to, era: era} when is_integer(to) -> era
        _other -> nil
      end)

    %{
      cldr_calendar_type: cldr_calendar_type,
      year_mode: year_mode,
      records: records,
      forward_era: forward_era,
      before_era: before_era
    }
  end

  # Every era boundary is a proleptic Gregorian date. The
  # `gregorian_year` kept on each record is the year the era begins,
  # which the Japanese year-of-era arithmetic counts from.
  defp era_record([era, %{start: [year, month, day]} = span]) do
    %{
      era: era,
      from: Calendar.ISO.date_to_iso_days(year, month, day),
      gregorian_year: year,
      code: span[:code]
    }
  end

  defp era_record([era, %{end: [year, month, day]} = span]) do
    %{
      era: era,
      to: Calendar.ISO.date_to_iso_days(year, month, day),
      gregorian_year: year,
      code: span[:code]
    }
  end

  defp eras_for_calendar(cldr_calendar_type) do
    case Map.fetch(Localize.SupplementalData.calendars(), cldr_calendar_type) do
      {:ok, %{eras: eras}} ->
        eras

      _other ->
        raise Localize.UnknownCalendarError, calendar: cldr_calendar_type
    end
  end
end
