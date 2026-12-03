defmodule Calendrical.DayStart do
  @moduledoc false

  # Shared "instant -> calendar date under a chosen day-start convention" logic
  # for calendars whose day begins at (or after) sunset observed from a
  # reference location: the Islamic calendars at Mecca/Cairo and the Hebrew
  # calendar at the observer's location (default Jerusalem). The public contract
  # is documented on each calendar's `date_at/2`.
  #
  # The caller resolves and passes the reference `location` and its
  # `utc_offset_seconds`; the offset fixes the 18:00 evening proxy and the civil
  # day whose boundary delimits the calendar day. `:sunset` is upper-limb
  # Maghrib and `:nightfall` is a solar-depression dusk, both computed via
  # `Astro` as real instants at the location (independent of daylight saving).
  #
  # `day_bounds/4` is the inverse for `:sunset`, calendar-relative: the
  # calendar passes its own place and offset, and the bounds of a day are the
  # sunsets of the evening before and of the day, found as `date_at/5` finds
  # its boundary, so `date_at/5` of the start is the date.

  @evening_day_start ~T[18:00:00]
  @default_nightfall_angle 8.5
  @valid_day_starts [:midnight, :evening, :sunset, :nightfall]

  @doc false
  # The error for an argument a calendar's `date_at/2` does not take.
  def invalid_argument(calendar, argument, value) do
    Calendrical.InvalidArgumentError.exception(
      function: {calendar, :date_at, 2},
      argument: argument,
      value: value
    )
  end

  @spec date_at(
          DateTime.t(),
          module(),
          Geo.PointZ.t() | Geo.Point.t(),
          integer(),
          Keyword.t()
        ) :: {:ok, Date.t()} | {:error, Exception.t()}
  def date_at(%DateTime{} = datetime, calendar, location, utc_offset_seconds, options) do
    day_start = Keyword.get(options, :day_start, :midnight)
    {reference_date, reference_time, instant} = reference_wall_clock(datetime, utc_offset_seconds)

    dusk = %{
      calendar: calendar,
      location: location,
      date: reference_date,
      instant: instant,
      utc_offset: utc_offset_seconds
    }

    with :ok <- validate_day_start(day_start),
         {:ok, roll} <- day_roll(day_start, dusk, reference_time, options) do
      reference_date
      |> Date.add(roll)
      |> to_calendar(calendar)
    end
  end

  defp validate_day_start(day_start) when day_start in @valid_day_starts do
    :ok
  end

  defp validate_day_start(other) do
    {:error, Calendrical.InvalidOptionValueError.exception(option: :day_start, value: other)}
  end

  # The instant in the reference location's standard-time wall clock: its
  # Gregorian date, its time of day, and the original instant for absolute
  # comparisons.
  defp reference_wall_clock(%DateTime{} = datetime, utc_offset_seconds) do
    unix = DateTime.to_unix(datetime, :second)
    local = DateTime.from_unix!(unix + utc_offset_seconds)
    {DateTime.to_date(local), DateTime.to_time(local), datetime}
  end

  defp day_roll(:midnight, _dusk, _time, _options) do
    {:ok, 0}
  end

  defp day_roll(:evening, _dusk, reference_time, _options) do
    rolled(Time.compare(reference_time, @evening_day_start) in [:eq, :gt])
  end

  # `:geometric` (Astro's default) is upper-limb sunset — h0 = -50' — i.e. Maghrib.
  defp day_roll(:sunset, dusk, _time, _options) do
    dusk_roll(:sunset, dusk, [])
  end

  defp day_roll(:nightfall, dusk, _time, options) do
    case Keyword.get(options, :nightfall_angle, @default_nightfall_angle) do
      angle when is_number(angle) ->
        # solar_elevation N maps to a sun altitude of -(N - 90), so a dusk at
        # `angle` degrees below the horizon is solar_elevation 90 + angle.
        dusk_roll(:nightfall, dusk, solar_elevation: 90.0 + angle)

      other ->
        {:error,
         Calendrical.InvalidOptionValueError.exception(option: :nightfall_angle, value: other)}
    end
  end

  # The dusk of the reference date at the reference offset, in UTC: Astro
  # chooses the evening whose date at `:utc_offset` is the reference date, so
  # far from Greenwich it is that day's evening and not the one before. Astro
  # answers `:no_time` where the sun does not reach the altitude that day.
  defp dusk_roll(day_start, dusk, astro_options) do
    options = [time_zone: :utc, utc_offset: dusk.utc_offset] ++ astro_options

    case Astro.sunset(dusk.location, dusk.date, options) do
      {:ok, moment} ->
        rolled(DateTime.compare(dusk.instant, moment) in [:eq, :gt])

      {:error, _no_dusk} ->
        {:error,
         Calendrical.NoDuskError.exception(
           day_start: day_start,
           location: dusk.location,
           date: dusk.date
         )}
    end
  end

  @doc false
  @spec day_bounds(Date.t(), module(), Geo.PointZ.t() | Geo.Point.t(), integer()) ::
          {:ok, {DateTime.t(), DateTime.t()}} | {:error, Exception.t()}
  def day_bounds(%Date{calendar: calendar} = date, calendar, location, utc_offset_seconds) do
    with {:ok, gregorian} <- to_gregorian(date),
         {:ok, start} <- sunset_on(Date.add(gregorian, -1), location, utc_offset_seconds),
         {:ok, stop} <- sunset_on(gregorian, location, utc_offset_seconds) do
      {:ok, {start, stop}}
    end
  end

  def day_bounds(%Date{calendar: other}, calendar, _location, _utc_offset_seconds) do
    {:error, Calendrical.IncompatibleCalendarError.exception(from: other, to: calendar)}
  end

  def day_bounds(other, calendar, _location, _utc_offset_seconds) do
    {:error, Calendrical.IncompatibleCalendarError.exception(from: other, to: calendar)}
  end

  # The sunset of a Gregorian date at the location, the evening whose date at
  # the offset is that date, as `dusk_roll/3` asks Astro for it.
  defp sunset_on(date, location, utc_offset_seconds) do
    case Astro.sunset(location, date, time_zone: :utc, utc_offset: utc_offset_seconds) do
      {:ok, moment} ->
        {:ok, moment}

      {:error, _no_sunset} ->
        {:error,
         Calendrical.NoDuskError.exception(day_start: :sunset, location: location, date: date)}
    end
  end

  # The Gregorian date of a calendar's date; one outside the calendar's
  # range raises from deep in the calculation, and is returned as its error.
  defp to_gregorian(%Date{calendar: calendar} = date) do
    Calendrical.convert_date(date, Calendar.ISO)
  rescue
    error in Calendrical.UnsupportedDateRangeError ->
      {:error, Calendrical.exception_with(error, calendar: calendar, value: date)}

    error in Calendrical.IslamicYearOutOfRangeError ->
      {:error, error}
  end

  defp rolled(true) do
    {:ok, 1}
  end

  defp rolled(false) do
    {:ok, 0}
  end

  # A date outside the range raises from deep in the calculation, about the
  # day the calculation reached; the error names the calendar and the date
  # that was being converted instead.
  defp to_calendar(%Date{} = gregorian_date, calendar) do
    Calendrical.convert_date(gregorian_date, calendar)
  rescue
    error in Calendrical.UnsupportedDateRangeError ->
      {:error, Calendrical.exception_with(error, calendar: calendar, value: gregorian_date)}

    error in Calendrical.IslamicYearOutOfRangeError ->
      {:error, error}
  end
end
