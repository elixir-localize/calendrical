defmodule Calendrical.Korean do
  @moduledoc """
  Implementation of the Korean lunisolar calendar.

  In a ‘regular’ Korean lunisolar calendar, one year
  is divided into 12 months, with one month corresponding
  to the time between two full moons.

  Since the cycle of the moon is not
  an even number of days, a month in the lunar calendar
  can vary between 29 and 30 days and a normal year can
  have 353, 354, or 355 days.

  The default epoch for the Korean lunisolar calendar
  is `~D[-2332-02-15]` which is the traditional year of
  the founding of the first Korean nation. The epoch can
  be changed by setting the `:korean_epoch` configuration
  key in `config.exs`:

      config :calendrical,
        korean_epoch: ~D[-2332-02-15]

  ## Two month numbering conventions

  The Korean lunisolar (Dangi) calendar (like the Japanese and Chinese
  ones) has **two distinct month numbering conventions**. Choosing the
  wrong one silently produces dates that are off by one full lunar month
  after the intercalary month in leap years. The conventions are:

  * **Ordinal** — months counted monotonically 1..12 in ordinary years
    and 1..13 in leap years. The intercalary appears at whatever position
    the astronomical no-zhongqi rule places it; it is not separately
    labelled. This is the convention `Date.new/4` accepts, the `Date.t`
    struct stores, and `Date.convert/2` returns. It is what the standard
    `Calendar` behaviour callbacks expect.

  * **Traditional** — months always numbered 1..12, with the intercalary
    expressed as `{month, :leap}` (read 윤N월 in Korean — "intercalary Nth
    month") where `month` is the *preceding* traditional month number.
    This is the convention used by cultural references and primary
    sources. `#{inspect(__MODULE__)}.new/3` and the return value of
    `lunar_month_of_year/1` use this convention.

  Converting between the two: if a year is a leap year, traditional
  numbers below the leap-month position equal the ordinal numbers, and
  traditional numbers at or above the leap-month position equal
  ordinal-minus-one. `leap_month/1` returns the **ordinal** position of
  the intercalary; `traditional_leap_month/1` returns the **traditional**
  number that the intercalary repeats.

  ## The meridian

  Month starts are reckoned at Seoul: local mean time (UTC+8:27:52)
  before 1908, UTC+8:30 from 1908 to 1911 and from 1954 to 1961, and
  UTC+9 otherwise, as Dershowitz and Reingold give them. ICU reckons the
  years before 1912 at UTC+8, so five month starts in those years differ
  from ICU's by a day. A new moon within a minute of midnight, as in
  August 2051 and August 2074, is inside the uncertainty of the
  ephemeris, and the month it begins is uncertain by a day.

  ## Astro must be started

  This calendar's functions compute its months with Astro, from the JPL
  ephemeris Astro loads when it starts, and raise if Astro is not
  started. The `:calendrical` application and `Calendrical.Supervisor`
  start Astro when it is not running; an application that starts neither
  starts Astro first, with its application or `Astro.Supervisor`. The
  [supervision guide](supervision.html) gives the order.

  """
  use Calendrical.Calendar.Lunisolar,
    epoch: Application.compile_env(:calendrical, :korean_epoch, ~D[-2332-02-15]),
    cldr_calendar_type: :dangi,
    location: &__MODULE__.location/1

  import Astro.Math,
    only: [
      angle: 3,
      mt: 1
    ]

  alias Astro.Time
  alias Calendrical.Lunisolar

  @thanksgiving_month 8
  @thanksgiving_day 15
  @korea_1908 Calendrical.Gregorian.date_to_iso_days(1908, 4, 1)
  @korea_1912 Calendrical.Gregorian.date_to_iso_days(1912, 1, 1)
  @korea_1954 Calendrical.Gregorian.date_to_iso_days(1954, 3, 21)
  @korea_1961 Calendrical.Gregorian.date_to_iso_days(1961, 8, 10)

  @doc """
  Returns the Gregorian date of Korean thanksgiving
  (15th day of 8th lunar month) for a given Gregorian year.

  ### Arguments

  * `year` is any year in the Gregorian calendar.

  ### Returns

  * `{:ok, date}` where `date` is the Gregorian date of Korean thanksgiving (Chuseok) for
    the given year, or

  * `{:error, exception}` as `gregorian_date_for_lunar/3` returns it.

  ### Examples

      iex> Calendrical.Korean.thanksgiving_for_gregorian_year(2021)
      {:ok, ~D[2021-09-21]}

      iex> Calendrical.Korean.thanksgiving_for_gregorian_year(2022)
      {:ok, ~D[2022-09-10]}

      iex> Calendrical.Korean.thanksgiving_for_gregorian_year(2023)
      {:ok, ~D[2023-09-29]}

  """
  @spec thanksgiving_for_gregorian_year(Calendar.year()) ::
          {:ok, Date.t()} | {:error, Exception.t()}
  def thanksgiving_for_gregorian_year(gregorian_year) do
    gregorian_date_for_lunar(gregorian_year, @thanksgiving_month, @thanksgiving_day)
  end

  @doc """
  Returns the Gregorian date of Korean thanksgiving (Chuseok) for a given Gregorian year,
  as `thanksgiving_for_gregorian_year/1` does, or raises.

  ### Arguments

  * `gregorian_year` is any year in the Gregorian calendar.

  ### Returns

  * The `t:Date.t/0` of Korean thanksgiving (Chuseok).

  Raises the exception `gregorian_date_for_lunar/3` returns.

  ### Examples

      iex> {:ok, date} = Calendrical.Korean.thanksgiving_for_gregorian_year(2023)
      iex> Calendrical.Korean.thanksgiving_for_gregorian_year!(2023) == date
      true

  """
  @spec thanksgiving_for_gregorian_year!(Calendar.year()) :: Date.t()
  def thanksgiving_for_gregorian_year!(gregorian_year) do
    Calendrical.Calendar.Lunisolar.unwrap!(thanksgiving_for_gregorian_year(gregorian_year))
  end

  @doc false
  def new_moon_on_or_after(iso_days) do
    Lunisolar.new_moon_on_or_after(iso_days, &location/1)
  end

  # The place and the time the calendar is reckoned in: `{latitude,
  # longitude, altitude, offset}`, the offset from UTC in days. Only the
  # offset is used, to place new moons and solar terms on a civil day: Seoul
  # local mean time, then the offsets Korea has kept since 1908.

  @doc false
  @spec location(Time.time()) :: {Astro.angle(), Astro.angle(), Astro.meters(), number()}
  def location(iso_days) do
    offset = korean_offset(iso_days)
    {angle(37, 34, 0), angle(126, 58, 0), mt(0), Astro.Time.hours_to_days(offset)}
  end

  @doc false
  def korean_offset(iso_days) do
    cond do
      iso_days < @korea_1908 -> 3809 / 450
      iso_days < @korea_1912 -> 8.5
      iso_days < @korea_1954 -> 9
      iso_days < @korea_1961 -> 8.5
      true -> 9
    end
  end
end
