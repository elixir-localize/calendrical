defmodule Calendrical.Islamic.UmmAlQura do
  @moduledoc """
  Implementation of the Saudi Arabian Umm al-Qura calendar.

  The Umm al-Qura (أم القرى, "Mother of Towns" — a name for Mecca) calendar
  is the official Hijri calendar of the Kingdom of Saudi Arabia and the
  basis for date calculations published by the King Abdulaziz City for
  Science and Technology (KACST). It differs from the purely tabular
  Hijri calendars (`Calendrical.Islamic.Civil` and
  `Calendrical.Islamic.Tbla`) in that the start of each month is
  determined by an astronomical observation rule applied at Mecca rather
  than by a fixed arithmetic cycle. Individual months may therefore
  deviate from the tabular value by up to a day.

  This module embeds the official month lengths published by KACST,
  compiled from `priv/umm_al_qura_month_lengths.csv` into one bit per
  month, and ICU's for the century after them, from
  `priv/umm_al_qura_icu_month_lengths.csv`. Converting an Umm al-Qura date to the Gregorian calendar is an
  O(1) lookup, and the reverse a binary search over the years, with no
  floating-point arithmetic at runtime.

  ## Coverage

  The tables cover **1 AH through 1600 AH** (19 July 622 CE through
  25 November 2174 CE): KACST's published month lengths for 1 to 1500 AH,
  the full range it publishes, and ICU4C's for 1501 to 1600 AH (from
  `islamcal.cpp`, under the Unicode License), which take up from KACST's
  without a gap. Run `mix calendrical.umm_al_qura.verify --kacst` to
  compare the tables with KACST's current data.

  Years before and after the tables are those of the arithmetic civil
  calendar, `Calendrical.Islamic.Civil`, as ICU falls back to it outside
  its own table. Civil 1 Muharram 1 AH and 1601 AH are the days the
  tables begin and end on, so no year at either join is lengthened or
  shortened. The year before 1 AH is year 0.

  From 1300 AH this calendar is ICU's day for day. Before 1300 AH ICU
  has no table and takes the civil calendar's months, where this one
  keeps KACST's published months: 8,567 of the 15,588 months of 1 to
  1299 AH begin on another day, most of them a day earlier here.

  Before 1.4.0 this calendar used R.H. van Gent's tables. Those are an
  astronomical reconstruction, reproduced by
  `Calendrical.Islamic.UmmAlQura.Astronomical`, and differ from KACST's
  official table in 695 months between 1356 and 1500 AH. The published
  rule they apply is KACST's through 1450 AH; from 1451 AH KACST's
  projected months begin a third of months a day later, as
  `Calendrical.Islamic.UmmAlQura.Astronomical` explains.

  Days begin at midnight by default. `date_at/2` maps an absolute instant to
  the Hijri date under a chosen day-start convention — midnight, an 18:00
  proxy, or true sunset (Maghrib) at Mecca.

  ## Reference

  * KACST official month lengths,
    <https://umqserv.kacst.gov.sa/api/v1/DateConversion/GetHijriMonthLengths>.

  * R.H. van Gent, "The Umm al-Qura Calendar of Saudi Arabia",
    <https://webspace.science.uu.nl/~gent0113/islam/ummalqura.htm>.

  ## Astro must be started

  The dates need no astronomy, but `date_at/2` and `day_bounds/1`
  compute sunset with Astro, from the JPL ephemeris Astro loads when it
  starts, and raise if Astro is not started. The `:calendrical`
  application and `Calendrical.Supervisor` start Astro when it is not
  running; an application that starts neither starts Astro first, with
  its application or `Astro.Supervisor`. The [supervision
  guide](supervision.html) gives the order.

  """

  use Calendrical.Calendar,
    epoch: ~D[0622-07-19 Calendrical.Gregorian],
    cldr_calendar_type: :islamic_umalqura,
    months_in_year: 12,
    weeks: [first_day: 7]

  alias Calendrical.Islamic.Civil

  @type year :: integer()
  @type month :: 1..12
  @type day :: 1..30

  # The month lengths, one row per Hijri year from 1 AH:
  # `year,days_in_month_1,...,days_in_month_12`. KACST's published ones for
  # 1 to 1500 AH, then ICU4C's for 1501 to 1600 AH.
  @month_lengths_file "./priv/umm_al_qura_month_lengths.csv"
  @icu_month_lengths_file "./priv/umm_al_qura_icu_month_lengths.csv"
  @external_resource @month_lengths_file
  @external_resource @icu_month_lengths_file

  @month_lengths (for file <- [@month_lengths_file, @icu_month_lengths_file],
                      row <- file |> File.read!() |> String.split(~r/\r?\n/, trim: true) |> tl() do
                    [year | lengths] = row |> String.split(",") |> Enum.map(&String.to_integer/1)
                    {year, lengths}
                  end)

  # A malformed data file must fail the build rather than encode a wrong
  # month length: the years must run consecutively from 1 AH, each with
  # twelve months of 29 or 30 days.
  for {{year, lengths}, expected_year} <- Enum.with_index(@month_lengths, 1),
      year != expected_year or length(lengths) != 12 or
        not Enum.all?(lengths, &(&1 in 29..30)) do
    raise "Umm al-Qura month lengths: invalid row for year #{year}: #{inspect(lengths)}"
  end

  @min_year @month_lengths |> List.first() |> elem(0)
  @max_year @month_lengths |> List.last() |> elem(0)

  # One 12-bit mask per year, Muharram in the most significant bit: 1 for a
  # 30-day month and 0 for a 29-day month.
  @year_masks @month_lengths
              |> Enum.map(fn {_year, lengths} ->
                Enum.reduce(lengths, 0, fn days, mask -> Bitwise.bsl(mask, 1) + days - 29 end)
              end)
              |> List.to_tuple()

  # The ISO day number of 1 Muharram of every year, from 1 AH (the
  # calendar's epoch) to the year after the last, so each year is bounded
  # by consecutive entries.
  @year_starts @month_lengths
               |> Enum.scan(@epoch, fn {_year, lengths}, start -> start + Enum.sum(lengths) end)
               |> then(&List.to_tuple([@epoch | &1]))

  @min_iso_days @epoch
  @max_iso_days elem(@year_starts, tuple_size(@year_starts) - 1) - 1

  # Great Mosque of Mecca (al-Masjid al-Ḥarām) — the reference location for
  # the Umm al-Qura calendar, matching Calendrical.Islamic.UmmAlQura.Astronomical.
  @mecca_location struct!(Geo.PointZ, coordinates: {39.8262, 21.4225, 277.0})

  # Saudi Arabia observes UTC+3 all year (no daylight saving).
  @mecca_utc_offset_seconds 3 * 60 * 60

  @doc """
  Returns the Umm al-Qura date in effect at a given instant, under a chosen
  day-start convention.

  The Islamic day traditionally begins at sunset, so after sunset the
  Umm al-Qura date is already the following day. This function maps an
  absolute instant to the Hijri date, choosing the day boundary with the
  `:day_start` option. All boundaries are evaluated **at Mecca** — where the
  Umm al-Qura calendar is defined — so the result is the official Hijri date
  for that instant regardless of the observer's own time zone.

  For the plain civil-day mapping (the calendar's default), convert a date
  directly with `Date.convert/2` instead.

  ### Arguments

  * `datetime` is a `t:DateTime.t/0` — an absolute instant. Its own time zone
    is used only to fix the instant; the day boundary is always taken at Mecca.

  ### Options

  * `:day_start` selects the moment the Umm al-Qura day begins:

    * `:midnight` (the default) — the day begins at 00:00 Mecca time, i.e. the
      ordinary civil-day mapping.

    * `:evening` — the day begins at 18:00 Mecca time, the fixed-clock proxy
      for sunset used by many implementations.

    * `:sunset` — the day begins at true sunset (Maghrib) at Mecca, computed
      astronomically via `Astro`. This is upper-limb sunset, which differs by a
      minute or two from the centre-of-disk sunset that
      `Calendrical.Islamic.UmmAlQura.Astronomical` uses to start each month.

  ### Returns

  * `{:ok, date}` — an Umm al-Qura `t:Date.t/0`.

  * `{:error, %Calendrical.InvalidOptionValueError{}}` for an invalid
    `:day_start` or `:nightfall_angle`.

  * `{:error, %Calendrical.UnsupportedDateRangeError{}}` for a date outside
    the range the calendar or Astro covers.

  * `{:error, %Calendrical.NoDuskError{}}` where the sun does not set, or
    nightfall does not occur, at the location on that day.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for a `datetime`
    that is not a `t:DateTime.t/0` or `options` that are not a keyword
    list.

  ### Examples

      # Morning at Mecca: every convention agrees.
      iex> Calendrical.Islamic.UmmAlQura.date_at(~U[2025-03-01 06:00:00Z])
      {:ok, ~D[1446-09-01 Calendrical.Islamic.UmmAlQura]}

      # After sunset the evening convention has rolled to the next Hijri day.
      iex> Calendrical.Islamic.UmmAlQura.date_at(~U[2025-03-01 16:00:00Z], day_start: :evening)
      {:ok, ~D[1446-09-02 Calendrical.Islamic.UmmAlQura]}

  """
  @spec date_at(DateTime.t(), Keyword.t()) :: {:ok, Date.t()} | {:error, Exception.t()}
  def date_at(datetime, options \\ [])

  def date_at(%DateTime{} = datetime, options) when is_list(options) do
    Calendrical.DayStart.date_at(
      datetime,
      __MODULE__,
      @mecca_location,
      @mecca_utc_offset_seconds,
      options
    )
  end

  def date_at(%DateTime{}, options) do
    {:error, Calendrical.DayStart.invalid_argument(__MODULE__, :options, options)}
  end

  def date_at(datetime, _options) do
    {:error, Calendrical.DayStart.invalid_argument(__MODULE__, :datetime, datetime)}
  end

  @doc """
  Returns the bounds of a Umm al-Qura day: the UTC instants of the
  sunset it begins at, on the evening before, and of the sunset it ends at.

  A day start is the calendar's own: it begins at sunset (upper-limb, as
  `date_at/2` with `day_start: :sunset` takes it) at Mecca, and takes no
  location, time zone or boundary. It is the inverse of `date_at/2` with
  `day_start: :sunset`: `date_at/2` of the start is the date, and of any
  instant before it the day before.

  ### Arguments

  * `date` is a `t:Date.t/0` of this calendar.

  ### Returns

  * `{:ok, {start, stop}}`, two UTC `t:DateTime.t/0`: the day is the
    half-open span from `start` to `stop`.

  * `{:error, %Calendrical.IncompatibleCalendarError{}}` for a date of
    another calendar.

  * `{:error, %Calendrical.UnsupportedDateRangeError{}}` for a date outside
    the range the calendar or Astro covers.

  ### Examples

      # 1 Shawwal 1446, Eid al-Fitr, begins at sunset in Mecca on the evening before.
      iex> {:ok, date} = Date.convert(~D[2025-03-30], Calendrical.Islamic.UmmAlQura)
      iex> {:ok, {start, stop}} = Calendrical.Islamic.UmmAlQura.day_bounds(date)
      iex> {DateTime.truncate(start, :second), DateTime.truncate(stop, :second)}
      {~U[2025-03-29 15:34:37Z], ~U[2025-03-30 15:34:56Z]}
      iex> Calendrical.Islamic.UmmAlQura.date_at(start, day_start: :sunset) == {:ok, date}
      true
  """
  @spec day_bounds(Date.t()) :: {:ok, {DateTime.t(), DateTime.t()}} | {:error, Exception.t()}
  def day_bounds(date) do
    Calendrical.DayStart.day_bounds(date, __MODULE__, @mecca_location, @mecca_utc_offset_seconds)
  end

  @doc """
  Returns the IANA time zone of the calendar's own place, Mecca: the
  clock its days' bounds (`day_bounds/1`) are read on, and the zone a civil
  day beside them is a day in.

  ### Returns

  * The zone, a string.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.time_zone()
      "Asia/Riyadh"

  """
  @spec time_zone() :: String.t()
  def time_zone do
    "Asia/Riyadh"
  end

  @doc """
  Returns the first Hijri year covered by the embedded Umm al-Qura
  tables.

  ### Returns

  * The first Hijri year of the tables, as an integer.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.min_year()
      1

  """
  # The literal bound of the shipped table; dialyzer keeps this spec
  # synchronized with the data.
  @spec min_year() :: 1
  def min_year do
    @min_year
  end

  @doc """
  Returns the last Hijri year covered by the embedded Umm al-Qura
  tables: KACST's to 1500 AH, then ICU's.

  ### Returns

  * The last Hijri year of the tables, as an integer.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.max_year()
      1600

  """
  # The literal bound of the shipped reference table; dialyzer
  # keeps this spec synchronized with the data.
  @spec max_year() :: 1600
  def max_year do
    @max_year
  end

  @doc """
  Returns the Gregorian `t:Calendar.date/0` of the first day of the given
  Hijri month according to the official Umm al-Qura tables.

  ### Arguments

  * `hijri_year` is the Hijri year.

  * `hijri_month` is the Hijri month, from `1` to `12`.

  ### Returns

  * `{:ok, date}` where `date` is the Gregorian `t:Date.t/0` of the
    first day of the month.

  * `{:error, %Calendrical.IslamicYearOutOfRangeError{}}` if the
    requested month falls outside the embedded data range, where the
    calendar's months are the civil calendar's.

  * `{:error, %Calendrical.InvalidMonthError{}}` for a month that is
    not `1` to `12`.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.first_day_of_month(1446, 9)
      {:ok, ~D[2025-03-01]}

      iex> {:error, %Calendrical.IslamicYearOutOfRangeError{}} =
      ...>   Calendrical.Islamic.UmmAlQura.first_day_of_month(1700, 1)

      iex> {:error, %Calendrical.InvalidMonthError{year: 1446, month: 13}} =
      ...>   Calendrical.Islamic.UmmAlQura.first_day_of_month(1446, 13)

  """
  @spec first_day_of_month(year, month) ::
          {:ok, Date.t()} | {:error, Exception.t()}
  def first_day_of_month(hijri_year, hijri_month)
      when is_integer(hijri_year) and hijri_year in @min_year..@max_year and
             is_integer(hijri_month) and hijri_month in 1..12 do
    {:ok, Date.from_gregorian_days(first_iso_day(hijri_year, hijri_month))}
  end

  def first_day_of_month(hijri_year, hijri_month)
      when is_integer(hijri_year) and is_integer(hijri_month) and hijri_month in 1..12 do
    {:error, out_of_range_error(hijri_year)}
  end

  def first_day_of_month(hijri_year, hijri_month) when is_integer(hijri_year) do
    {:error,
     Calendrical.InvalidMonthError.exception(
       calendar: __MODULE__,
       year: hijri_year,
       month: hijri_month
     )}
  end

  def first_day_of_month(hijri_year, _hijri_month) do
    {:error,
     Calendrical.IslamicYearOutOfRangeError.exception(
       year: hijri_year,
       min_year: @min_year,
       max_year: @max_year
     )}
  end

  @doc """
  Determines if the given Umm al-Qura date is valid.

  A date is valid if its `month` is in `1..12` and its `day` is between
  1 and the number of days in that month: by the published tables for
  1 AH to 1500 AH, and by the civil calendar for other years.

  ### Arguments

  * `year` is the Hijri year.

  * `month` is the Hijri month.

  * `day` is the day of the month.

  ### Returns

  * `true` if the date is valid, otherwise `false`.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.valid_date?(1446, 9, 1)
      true

      iex> Calendrical.Islamic.UmmAlQura.valid_date?(1446, 13, 1)
      false

  """
  @impl true
  def valid_date?(year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) and
             year >= @min_year and year <= @max_year and
             month in 1..12 and day in 1..30 do
    day <= days_in_month(year, month)
  end

  def valid_date?(year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) and
             (year < @min_year or year > @max_year) do
    Civil.valid_date?(year, month, day)
  end

  def valid_date?(_year, _month, _day) do
    false
  end

  @doc """
  Returns whether the given Hijri `year` is a leap year (355 days).

  ### Arguments

  * `year` is the Hijri year.

  ### Returns

  * `true` if the year has 355 days, otherwise `false`.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.leap_year?(1447)
      true

      iex> Calendrical.Islamic.UmmAlQura.leap_year?(1446)
      false

  """
  @impl true
  def leap_year?(year) when is_integer(year) do
    case days_in_year_lookup(year) do
      {:ok, 355} -> true
      {:ok, 354} -> false
      :error -> Civil.leap_year?(year)
    end
  end

  @doc """
  Returns the number of days in the given Hijri `year` and `month`.
  Months are 29 or 30 days as determined by the published Umm al-Qura
  tables, or by the civil calendar outside them.

  ### Arguments

  * `year` is the Hijri year.

  * `month` is the Hijri month, from `1` to `12`.

  ### Returns

  * The number of days in the month, `29` or `30`, or

  * `{:error, %Calendrical.InvalidMonthError{}}` for a month the year
    does not have, or

  * `{:error, %Calendrical.MissingFieldsError{}}` where the year or the
    month is `nil`.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.days_in_month(1446, 9)
      29

  """
  @impl true
  @spec days_in_month(year, month) :: 29..30 | {:error, Exception.t()}
  def days_in_month(year, month) when month in 1..12 do
    case days_in_month_lookup(year, month) do
      {:ok, days} -> days
      :error when is_integer(year) -> Civil.days_in_month(year, month)
      :error -> raise out_of_range_error(year)
    end
  end

  @doc """
  Returns the number of ISO days for the given Umm al-Qura
  `year`, `month`, and `day`, by the civil calendar outside the
  published tables.

  ### Arguments

  * `year` is the Hijri year.

  * `month` is the Hijri month.

  * `day` is the day of the month.

  ### Returns

  * The number of days since the ISO epoch, as an integer.

  ### Examples

      iex> Calendrical.Islamic.UmmAlQura.date_to_iso_days(1446, 9, 1) ==
      ...>   Date.to_gregorian_days(~D[2025-03-01])
      true

  """
  @spec date_to_iso_days(year, month, day) :: integer()
  @impl true
  def date_to_iso_days(year, month, day)
      when is_integer(year) and year in @min_year..@max_year and
             is_integer(month) and month in 1..12 and is_integer(day) do
    first_iso_day(year, month) + day - 1
  end

  @impl true
  def date_to_iso_days(year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    Civil.date_to_iso_days(year, month, day)
  end

  @doc """
  Returns the Umm al-Qura `{year, month, day}` for the given ISO day
  number, by the civil calendar outside the published tables.

  ### Arguments

  * `iso_days` is the number of days since the ISO epoch.

  ### Returns

  * A `{year, month, day}` tuple.

  ### Examples

      iex> iso_days = Date.to_gregorian_days(~D[2025-03-01])
      iex> Calendrical.Islamic.UmmAlQura.date_from_iso_days(iso_days)
      {1446, 9, 1}

  """
  @spec date_from_iso_days(integer()) :: {year, month, day}
  @impl true
  def date_from_iso_days(iso_days)
      when is_integer(iso_days) and iso_days >= @min_iso_days and iso_days <= @max_iso_days do
    year = year_containing(iso_days, @min_year, @max_year)
    {month, first} = month_containing(year, iso_days)
    {year, month, iso_days - first + 1}
  end

  @impl true
  def date_from_iso_days(iso_days) when is_integer(iso_days) do
    Civil.date_from_iso_days(iso_days)
  end

  # ── Internal helpers ──────────────────────────────────────────────────────

  defp days_in_year_lookup(year) when is_integer(year) and year in @min_year..@max_year do
    {:ok, elem(@year_starts, year) - elem(@year_starts, year - 1)}
  end

  defp days_in_year_lookup(_year) do
    :error
  end

  defp days_in_month_lookup(year, month) when is_integer(year) and year in @min_year..@max_year do
    {:ok, month_length(year, month)}
  end

  defp days_in_month_lookup(_year, _month) do
    :error
  end

  # The ISO day number of the first day of `year`/`month`: the start of the
  # year plus 29 days for every earlier month, and one more for each of
  # those that has 30 days.
  defp first_iso_day(year, month) do
    elem(@year_starts, year - 1) + 29 * (month - 1) + thirty_day_months_before(year, month)
  end

  defp month_length(year, month) do
    case thirty_days(elem(@year_masks, year - 1), month) do
      0 -> 29
      1 -> 30
    end
  end

  # Shifting out the bits of `month` and the months after it leaves one bit
  # for each earlier month.
  defp thirty_day_months_before(year, month) do
    @year_masks |> elem(year - 1) |> Bitwise.bsr(13 - month) |> count_set_bits()
  end

  defp count_set_bits(0) do
    0
  end

  defp count_set_bits(bits) do
    Bitwise.band(bits, 1) + count_set_bits(Bitwise.bsr(bits, 1))
  end

  # 1 when `month` has 30 days in the year encoded by `mask`, otherwise 0.
  defp thirty_days(mask, month) do
    Bitwise.band(Bitwise.bsr(mask, 12 - month), 1)
  end

  # Binary search for the year whose first day is the latest one on or
  # before `iso_days`.
  defp year_containing(_iso_days, year, year) do
    year
  end

  defp year_containing(iso_days, low, high) do
    middle = div(low + high + 1, 2)

    if elem(@year_starts, middle - 1) <= iso_days do
      year_containing(iso_days, middle, high)
    else
      year_containing(iso_days, low, middle - 1)
    end
  end

  defp month_containing(year, iso_days) do
    month_containing(year, 1, first_iso_day(year, 1), iso_days)
  end

  defp month_containing(year, month, first, iso_days) do
    next = first + month_length(year, month)

    if month == 12 or iso_days < next do
      {month, first}
    else
      month_containing(year, month + 1, next, iso_days)
    end
  end

  defp out_of_range_error(year) do
    Calendrical.IslamicYearOutOfRangeError.exception(
      year: year,
      min_year: @min_year,
      max_year: @max_year
    )
  end
end
