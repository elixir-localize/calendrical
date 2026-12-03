defmodule Calendrical.Kday do
  @moduledoc """
  Provide K-Day functions for Dates, DateTimes and NaiveDateTimes.

  """

  import Calendrical,
    only: [
      date_to_iso_days: 1,
      date_from_iso_days: 2,
      weeks_to_days: 1
    ]

  @typedoc """
  The result of a k-day computation.

  When a k-day function is given a date, the result is a date in the
  calendar of that date. When it is given an integer number of ISO
  days, the result is an integer number of ISO days. An error tuple
  is returned if the result cannot be expressed as a date.

  """
  @type kday_result ::
          Calendar.day() | Date.t() | {:error, Exception.t()}

  @doc """
  Returns the date of the `day_of_week` on or before the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, or a `k` that is not 1 to 7, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.Kday.kday_on_or_before(~D[2016-02-29], 2)
      ~D[2016-02-23]

      iex> Calendrical.Kday.kday_on_or_before(~D[2017-11-30], 1)
      ~D[2017-11-27]

      iex> Calendrical.Kday.kday_on_or_before(~D[2017-06-30], 6)
      ~D[2017-06-24]

      iex> Calendrical.Kday.kday_on_or_before(~D[2023-09-29], 5)
      ~D[2023-09-29]

  """
  @spec kday_on_or_before(Calendar.day() | Date.t(), Calendrical.day_of_week()) ::
          kday_result()

  def kday_on_or_before(date, k) do
    kday(date, k, :kday_on_or_before, &on_or_before/2)
  end

  @doc """
  Returns the date of the `day_of_week` on or after the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, or a `k` that is not 1 to 7, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.Kday.kday_on_or_after(~D[2016-02-29], 2)
      ~D[2016-03-01]

      iex> Calendrical.Kday.kday_on_or_after(~D[2017-11-30], 1)
      ~D[2017-12-04]

      iex> Calendrical.Kday.kday_on_or_after(~D[2017-06-30], 6)
      ~D[2017-07-01]

      iex> Calendrical.Kday.kday_on_or_after(~D[2023-09-29], 5)
      ~D[2023-09-29]

  """
  @spec kday_on_or_after(Calendar.day() | Date.t(), Calendrical.day_of_week()) ::
          kday_result()

  def kday_on_or_after(date, k) do
    kday(date, k, :kday_on_or_after, &on_or_after/2)
  end

  @doc """
  Returns the date of the `day_of_week` nearest the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, or a `k` that is not 1 to 7, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.Kday.kday_nearest(~D[2016-02-29], 2)
      ~D[2016-03-01]

      iex> Calendrical.Kday.kday_nearest(~D[2017-11-30], 1)
      ~D[2017-11-27]

      iex> Calendrical.Kday.kday_nearest(~D[2017-06-30], 6)
      ~D[2017-07-01]

  """
  @spec kday_nearest(Calendar.day() | Date.t(), Calendrical.day_of_week()) ::
          kday_result()

  def kday_nearest(date, k) do
    kday(date, k, :kday_nearest, &nearest/2)
  end

  @doc """
  Returns the date of the `day_of_week` before the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, or a `k` that is not 1 to 7, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.Kday.kday_before(~D[2016-02-29], 2)
      ~D[2016-02-23]

      iex> Calendrical.Kday.kday_before(~D[2017-11-30], 1)
      ~D[2017-11-27]

      iex> Calendrical.Kday.kday_before(~D[2023-09-30], 5)
      ~D[2023-09-29]

      iex> Calendrical.Kday.kday_before(~D[2017-06-30], 6)
      ~D[2017-06-24]

  """
  @spec kday_before(Calendar.day() | Date.t(), Calendrical.day_of_week()) ::
          kday_result()

  def kday_before(date, k) do
    kday(date, k, :kday_before, &preceding/2)
  end

  @doc """
  Returns the date of the `day_of_week` after the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, or a `k` that is not 1 to 7, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.Kday.kday_after(~D[2016-02-29], 2)
      ~D[2016-03-01]

      iex> Calendrical.Kday.kday_after(~D[2017-11-30], 1)
      ~D[2017-12-04]

      iex> Calendrical.Kday.kday_after(~D[2017-06-30], 6)
      ~D[2017-07-01]

      iex> Calendrical.Kday.kday_after(~D[2021-03-28], 7)
      ~D[2021-04-04]

  """
  @spec kday_after(Calendar.day() | Date.t(), Calendrical.day_of_week()) ::
          kday_result()

  def kday_after(date, k) do
    kday(date, k, :kday_after, &following/2)
  end

  @doc """
  Returns the date of the `nth` `day_of_week` on or before/after the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `n` is the cardinal number of `k` before (negative `n`) or
    after (positive `n`) the specified date.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, an `n` that is not an integer or a `k` that is
    not 1 to 7, a `Calendrical.InvalidArgumentError`.

  ### Examples

      # Thanksgiving in the US
      iex> Calendrical.Kday.nth_kday(~D[2017-11-01], 4, 4)
      ~D[2017-11-23]

      # Labor day in the US
      iex> Calendrical.Kday.nth_kday(~D[2017-09-01], 1, 1)
      ~D[2017-09-04]

      # Daylight savings time starts in the US
      iex> Calendrical.Kday.nth_kday(~D[2017-03-01], 2, 7)
      ~D[2017-03-12]

  """
  @spec nth_kday(Calendar.day() | Date.t(), integer(), Calendrical.day_of_week()) ::
          kday_result()

  def nth_kday(date, n, k) when is_integer(n) do
    kday(date, k, :nth_kday, &nth(&1, n, &2))
  end

  def nth_kday(_date, n, _k) do
    {:error, invalid_argument(:nth_kday, 3, :n, n)}
  end

  @doc """
  Returns the date of the first `day_of_week` on or after the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, or a `k` that is not 1 to 7, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      # US election day
      iex> Calendrical.Kday.first_kday(~D[2017-11-02], 2)
      ~D[2017-11-07]

      # US Daylight savings end
      iex> Calendrical.Kday.first_kday(~D[2017-11-01], 7)
      ~D[2017-11-05]

  """
  @spec first_kday(Calendar.day() | Date.t(), Calendrical.day_of_week()) ::
          kday_result()

  def first_kday(date, k) do
    kday(date, k, :first_kday, &first/2)
  end

  @doc """
  Returns the date of the last `day_of_week` on or before the
  specified `date`.

  ### Arguments

  * `date` is `t:Calendar.date/0`, a `t:DateTime.t/0`,
    `t:NaiveDateTime.t/0` or ISO days since epoch.

  * `k` is an integer day of the week where `1` is Monday and `7`
    is Sunday.

  ### Returns

  * A `t:Calendar.date/0` in the calendar of the date provided as
    an argument.

  * An integer number of ISO days when `date` is a number of ISO days.

  * `{:error, exception}` for a date its calendar does not have, a
    `Calendrical.InvalidDateError`, or for a `date` that is neither a
    date nor an integer, or a `k` that is not 1 to 7, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      # Memorial Day in the US
      iex> Calendrical.Kday.last_kday(~D[2017-05-31], 1)
      ~D[2017-05-29]

  """
  @spec last_kday(Calendar.day() | Date.t(), Calendrical.day_of_week()) ::
          kday_result()

  def last_kday(date, k) do
    kday(date, k, :last_kday, &last/2)
  end

  # A k-day of a date, in the date's calendar, or of a number of ISO days,
  # as a number of ISO days; an error for anything else.
  defp kday(%{year: _, month: _, day: _, calendar: calendar} = date, k, _function, kday)
       when k in 1..7 do
    with iso_days when is_integer(iso_days) <- date_to_iso_days(date) do
      iso_days
      |> kday.(k)
      |> date_from_iso_days(calendar)
    end
  end

  defp kday(iso_days, k, _function, kday) when is_integer(iso_days) and k in 1..7 do
    kday.(iso_days, k)
  end

  defp kday(date, k, function, _kday) when k in 1..7 do
    {:error, invalid_argument(function, arity(function), :date, date)}
  end

  defp kday(_date, k, function, _kday) do
    {:error, invalid_argument(function, arity(function), :k, k)}
  end

  defp arity(:nth_kday) do
    3
  end

  defp arity(_function) do
    2
  end

  defp invalid_argument(function, arity, argument, value) do
    Calendrical.InvalidArgumentError.exception(
      function: {__MODULE__, function, arity},
      argument: argument,
      value: value
    )
  end

  defp on_or_before(iso_days, k) do
    # The Reingold formula needs a zero-based weekday (Sunday = 0):
    # when `iso_days - k` falls on a Sunday the subtraction must be
    # zero, not seven. `Calendrical.iso_days_to_day_of_week/1`
    # returns the documented 1..7 range, so compute the zero-based
    # value directly.
    iso_days - Integer.mod(iso_days - k + 6, 7)
  end

  defp on_or_after(iso_days, k) do
    on_or_before(iso_days + 6, k)
  end

  defp nearest(iso_days, k) do
    on_or_before(iso_days + 3, k)
  end

  defp preceding(iso_days, k) do
    on_or_before(iso_days - 1, k)
  end

  defp following(iso_days, k) do
    on_or_after(iso_days + 1, k)
  end

  defp nth(iso_days, n, k) when n > 0 do
    on_or_after(iso_days, k) + weeks_to_days(n - 1)
  end

  defp nth(iso_days, n, k) do
    on_or_before(iso_days, k) + weeks_to_days(n + 1)
  end

  defp first(iso_days, k) do
    nth(iso_days, 1, k)
  end

  defp last(iso_days, k) do
    nth(iso_days, -1, k)
  end
end
