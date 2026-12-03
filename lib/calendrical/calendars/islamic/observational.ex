defmodule Calendrical.Islamic.Observational do
  @moduledoc """
  Implementation of the *observational* (sighting-based) Islamic
  calendar.

  Unlike the tabular calendars in `Calendrical.Islamic.Civil` and
  `Calendrical.Islamic.Tbla`, the start of each lunar month in this
  calendar is determined by **actual visibility of the new crescent
  moon** at a sample location. The location used here is **Cairo,
  Egypt** (30.1° N, 31.3° E, 200 m), the canonical "Islamic location"
  used by Dershowitz & Reingold's *Calendrical Calculations*.

  This is the calendar identified by the CLDR `:islamic` calendar
  type. Days are assumed to begin at midnight.

  ## Visibility model

  Crescent visibility is computed by `Astro.new_visible_crescent/3`
  using the **Odeh (2006)** criterion by default — a modern
  empirical model fitted against 737 historical sightings. The Odeh
  criterion replaces Reingold's older Shaukat criterion and is the
  basis for several national Islamic calendar committees.

  A month begins on the day after the evening its crescent is first
  predicted to be visible: that evening is the eve of the month's first
  day, when the Islamic day begins. Months are 29 or 30 days long
  depending on whether the crescent was visible on the eve of the 30th
  day; years are 354 or 355 days long. Because the Umm al-Qura rule
  declares a month once the moon sets after the sun, before a crescent
  can be seen, each month begins on the same day as in
  `Calendrical.Islamic.UmmAlQura` or a day later (so for every month of
  1400–1470 AH).

  ## Performance

  Each calendar conversion makes a small number of crescent
  visibility calls (typically 1-3, plus one new-moon search). The
  underlying astronomical computations are not cached, so users that
  need to convert many dates may benefit from caching results
  externally.

  ## Reference

  * Dershowitz & Reingold, *Calendrical Calculations* (4th ed.),
    Chapter 14, "The Islamic and Saudi Arabian Calendars".

  * Odeh, M. Sh. (2004), *New Criterion for Lunar Crescent
    Visibility*. Experimental Astronomy 18, 39–64.

  * CLDR `:islamic` calendar type.

  See also `Calendrical.Islamic.Rgsa` for the same algorithm applied
  at Mecca, and `Calendrical.Islamic.UmmAlQura` for the official
  Saudi tabular calendar.

  ICU's `islamic` calendar, and its `islamic-rgsa` alias, begin a month
  on the day after the conjunction rather than on a sighting, so they run
  a day ahead of this calendar in most months. Against the dates Saudi
  Arabia announces, this calendar is within a day and ICU is sometimes a
  day early.

  ## Astro must be started

  This calendar's functions compute its months and sunsets with Astro,
  from the JPL ephemeris Astro loads when it starts, and raise if Astro
  is not started. The `:calendrical` application and
  `Calendrical.Supervisor` start Astro when it is not running; an
  application that starts neither starts Astro first, with its
  application or `Astro.Supervisor`. The [supervision
  guide](supervision.html) gives the order.

  """

  use Calendrical.Calendar,
    epoch: ~D[0622-07-19 Calendrical.Gregorian],
    cldr_calendar_type: :islamic,
    months_in_year: 12,
    weeks: [first_day: 7],
    month_lengths: Map.new(1..12, &{&1, 29..30//1})

  alias Calendrical.Islamic.Visibility

  @type year :: integer()
  @type month :: 1..12
  @type day :: 1..30

  # Cairo, Egypt — the "islamic-location" constant from Reingold.
  @cairo struct!(Geo.PointZ, coordinates: {31.3, 30.1, 200.0})

  @mean_synodic_month 29.530588853

  @doc """
  Returns the geographic location used to determine crescent
  visibility for this calendar.

  ### Returns

  * A `t:Geo.PointZ.t/0` for Cairo, Egypt (Reingold's canonical
    "Islamic location").

  ### Examples

      iex> Calendrical.Islamic.Observational.location().coordinates
      {31.3, 30.1, 200.0}

  """
  @spec location() :: Geo.PointZ.t()
  def location do
    @cairo
  end

  @doc """
  Returns the observational Hijri date in effect at a given instant, under a
  chosen day-start convention.

  The Islamic day begins at sunset, so after sunset at the observation point
  (Cairo) the date is already the following day. This maps an absolute instant
  to the Hijri date, choosing the boundary with the `:day_start` option, always
  evaluated **at Cairo** (the calendar's reference location).

  For the plain civil-day mapping (the calendar's default), convert a date
  directly with `Date.convert/2` instead.

  ### Arguments

  * `datetime` is a `t:DateTime.t/0` — an absolute instant. Its own time zone
    fixes the instant; the day boundary is always taken at Cairo.

  ### Options

  * `:day_start` selects the moment the day begins:

    * `:midnight` (the default) — 00:00 Cairo standard time, the ordinary
      civil-day mapping.

    * `:evening` — 18:00 Cairo standard time, the fixed-clock proxy for sunset.

    * `:sunset` — true sunset (Maghrib) at Cairo, computed via `Astro`.

  ### Returns

  * `{:ok, date}` — an observational Hijri `t:Date.t/0`.

  * `{:error, %Calendrical.InvalidOptionValueError{}}` for an invalid
    `:day_start` or `:nightfall_angle`.

  * `{:error, %Calendrical.UnsupportedDateRangeError{}}` for a date more
    than 50,000 years from 2000, beyond the range Astro answers for.

  * `{:error, %Calendrical.NoDuskError{}}` where the sun does not set, or
    nightfall does not occur, at the location on that day.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for a `datetime`
    that is not a `t:DateTime.t/0` or `options` that are not a keyword
    list.

  ### Examples

      iex> {:ok, date} = Calendrical.Islamic.Observational.date_at(~U[2025-03-01 06:00:00Z])
      iex> date.calendar
      Calendrical.Islamic.Observational

  """
  @spec date_at(DateTime.t(), Keyword.t()) :: {:ok, Date.t()} | {:error, Exception.t()}
  def date_at(datetime, options \\ [])

  def date_at(%DateTime{} = datetime, options) when is_list(options) do
    Calendrical.DayStart.date_at(datetime, __MODULE__, location(), 2 * 60 * 60, options)
  end

  def date_at(%DateTime{}, options) do
    {:error, Calendrical.DayStart.invalid_argument(__MODULE__, :options, options)}
  end

  def date_at(datetime, _options) do
    {:error, Calendrical.DayStart.invalid_argument(__MODULE__, :datetime, datetime)}
  end

  @doc """
  Returns the bounds of a observational Hijri day: the UTC instants of the
  sunset it begins at, on the evening before, and of the sunset it ends at.

  A day start is the calendar's own: it begins at sunset (upper-limb, as
  `date_at/2` with `day_start: :sunset` takes it) at Cairo, the calendar's reference location, where it predicts each month's crescent, and takes no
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

      # The day begins at sunset in Cairo on the evening before.
      iex> {:ok, date} = Date.convert(~D[2025-03-30], Calendrical.Islamic.Observational)
      iex> {:ok, {start, stop}} = Calendrical.Islamic.Observational.day_bounds(date)
      iex> {DateTime.truncate(start, :second), DateTime.truncate(stop, :second)}
      {~U[2025-03-29 16:11:45Z], ~U[2025-03-30 16:12:21Z]}
      iex> Calendrical.Islamic.Observational.date_at(start, day_start: :sunset) == {:ok, date}
      true
  """
  @spec day_bounds(Date.t()) :: {:ok, {DateTime.t(), DateTime.t()}} | {:error, Exception.t()}
  def day_bounds(date) do
    Calendrical.DayStart.day_bounds(date, __MODULE__, location(), 2 * 60 * 60)
  end

  @doc """
  Returns the IANA time zone of the calendar's own place, Cairo: the
  clock its days' bounds (`day_bounds/1`) are read on, and the zone a civil
  day beside them is a day in.

  ### Returns

  * The zone, a string.

  ### Examples

      iex> Calendrical.Islamic.Observational.time_zone()
      "Africa/Cairo"

  """
  @spec time_zone() :: String.t()
  def time_zone do
    "Africa/Cairo"
  end

  # ── Configuration overrides ──────────────────────────────────────────────

  @doc """
  Returns whether the given Hijri `year` is a 355-day year (the
  observational analogue of a "leap year").

  Year length varies between 354 and 355 days depending on actual
  crescent sightings, so this must be computed by comparing the
  starts of two successive years.

  ### Arguments

  * `year` is any Hijri year as an integer.

  ### Returns

  * `true` if the year contains 355 days; otherwise `false`.

  ### Examples

      iex> Calendrical.Islamic.Observational.leap_year?(1447)
      false

      iex> Calendrical.Islamic.Observational.leap_year?(1446)
      true

  """
  @impl true
  @spec leap_year?(year) :: boolean()
  def leap_year?(year) when is_integer(year) do
    days_in_year(year) > 354
  end

  @doc """
  Returns the number of days in the given Hijri `year` and `month`
  (29 or 30, determined by actual crescent visibility).

  ### Arguments

  * `year` is any Hijri year as an integer.

  * `month` is a Hijri month in the range `1..12`.

  ### Returns

  * The number of days in the month (`29` or `30`), or

  * `{:error, %Calendrical.UnsupportedDateRangeError{}}` for a month more
    than 50,000 years from 2000, or

  * `{:error, %Calendrical.InvalidMonthError{}}` for a month that is not
    `1..12`, or

  * `{:error, %Calendrical.MissingFieldsError{}}` where the year or the
    month is `nil`.

  ### Examples

      iex> Calendrical.Islamic.Observational.days_in_month(1446, 1)
      30

      iex> Calendrical.Islamic.Observational.days_in_month(1446, 5)
      29

  """
  @impl true
  @spec days_in_month(year, month) :: 29..30 | {:error, Exception.t()}
  def days_in_month(year, month) when month in 1..12 do
    case month_length(year, month) do
      {:ok, days} -> days
      {:error, exception} -> {:error, Calendrical.exception_with(exception, calendar: __MODULE__)}
    end
  end

  @doc """
  Determines if the given `year`, `month`, and `day` form a valid
  observational Islamic date.

  ### Arguments

  * `year` is any positive Hijri year as an integer.

  * `month` is a Hijri month in the range `1..12`.

  * `day` is a Hijri day-of-month in the range `1..30`.

  ### Returns

  * `true` if the date is valid; otherwise `false`.

  ### Examples

      iex> Calendrical.Islamic.Observational.valid_date?(1446, 1, 30)
      true

      iex> Calendrical.Islamic.Observational.valid_date?(1446, 5, 30)
      false

  """
  @impl true
  @spec valid_date?(year, month, day) :: boolean()
  def valid_date?(year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) and
             year >= 1 and month in 1..12 and day in 1..30 do
    case month_length(year, month) do
      {:ok, days} -> day <= days
      {:error, _no_first_sighting} -> false
    end
  end

  def valid_date?(_year, _month, _day) do
    false
  end

  # ── Calendar conversion ──────────────────────────────────────────────────

  @doc """
  Returns the number of ISO days for the given observational
  Islamic `year`, `month`, and `day`.

  ### Arguments

  * `year` is any Hijri year as an integer.

  * `month` is a Hijri month in the range `1..12`.

  * `day` is a Hijri day-of-month in the range `1..30`.

  ### Returns

  * An integer count of days since the proleptic ISO epoch.

  * Raises `Calendrical.UnsupportedDateRangeError` if the date is more
    than 50,000 years from 2000, beyond the range Astro answers for.

  ### Examples

      iex> Calendrical.Islamic.Observational.date_to_iso_days(1446, 1, 1)
      739439

  """
  @spec date_to_iso_days(year, month, day) :: integer()
  @impl true
  def date_to_iso_days(year, month, day)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    first_day_of_month(year, month) + day - 1
  end

  @doc """
  Returns an observational Islamic `{year, month, day}` for the
  given ISO day number.

  ### Arguments

  * `iso_days` is an integer count of days since the proleptic
    ISO epoch.

  ### Returns

  * A three-tuple `{year, month, day}` in the observational Islamic
    calendar.

  * Raises `Calendrical.UnsupportedDateRangeError` if `iso_days` is
    more than 50,000 years from 2000, beyond the range Astro answers for.

  ### Examples

      iex> Calendrical.Islamic.Observational.date_from_iso_days(739_252)
      {1445, 6, 19}

  """
  @spec date_from_iso_days(integer()) :: {year, month, day}
  @impl true
  def date_from_iso_days(iso_days) do
    crescent = month_start_on_or_before(iso_days)
    elapsed_months = round((crescent - epoch()) / @mean_synodic_month)
    year = Integer.floor_div(elapsed_months, 12) + 1
    month = Integer.mod(elapsed_months, 12) + 1
    day = iso_days - crescent + 1
    {year, month, day}
  end

  # ── Internal helpers ─────────────────────────────────────────────────────

  # The ISO day number of the first day of (year, month). Months > 12
  # roll over into the next year so that `days_in_month/2` can compute
  # the length of month 12 by asking for month 13.
  defp first_day_of_month(year, 13) do
    first_day_of_month(year + 1, 1)
  end

  defp first_day_of_month(year, month) when month in 1..12 do
    case find_first_day_of_month(year, month) do
      {:ok, first_day} when is_integer(first_day) -> first_day
      {:error, exception} -> raise exception
    end
  end

  # The month's length as `{:ok, days}`, or an error when Astro cannot find
  # the month's first sighting — which is then no date at all, so
  # `valid_date?/3` answers false rather than raising.
  defp month_length(year, month) do
    with {:ok, first} <- find_first_day_of_month(year, month),
         {:ok, next} <- find_first_day_of_month(year, month + 1) do
      {:ok, next - first}
    end
  end

  # The first day of the month `iso_days` is in: placed between two kept
  # month starts, from the month the day's distance from the epoch gives,
  # and otherwise sought by the crescent from the day itself.
  defp month_start_on_or_before(iso_days) do
    elapsed_months = floor((iso_days - epoch()) / @mean_synodic_month)

    case Visibility.month_start_on_or_before(
           iso_days,
           elapsed_months,
           &find_first_day_of_elapsed_month/1
         ) do
      {:ok, first_day} -> first_day
      :error -> Visibility.phasis_on_or_before(iso_days, @cairo)
    end
  end

  defp find_first_day_of_elapsed_month(elapsed_months) do
    find_first_day_of_month(
      Integer.floor_div(elapsed_months, 12) + 1,
      Integer.mod(elapsed_months, 12) + 1
    )
  end

  defp find_first_day_of_month(year, 13) do
    find_first_day_of_month(year + 1, 1)
  end

  # A month's first day is kept once found (`Calendrical.YearCache`); the
  # crescent search it starts from is kept too, but finding where that
  # search starts takes a new moon.
  defp find_first_day_of_month(year, month) do
    Calendrical.YearCache.fetch_ok({__MODULE__, :first_day_of_month, year, month}, fn ->
      Visibility.find_phasis_on_or_before(midmonth(year, month), @cairo)
    end)
  end

  defp midmonth(year, month) do
    months_elapsed = (year - 1) * 12 + (month - 1)
    epoch() + floor((months_elapsed + 0.5) * @mean_synodic_month)
  end
end
