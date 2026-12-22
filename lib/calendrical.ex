defmodule Calendrical do
  @moduledoc """
  Calendar functions for calendars compatible with
  Elixir's `Calendar` behaviour.

  `Calendrical` supports the creation of calendars
  that are variations on the proleptic Calendrical.Gregorian
  calendar. It also adds additional functions, defined
  by the `Calendrical` behaviour, to support these
  derived calendars.

  The common purpose of these derived calendars is
  to support the creation and use of financial year
  calendars that are commonly used in business.

  There are two general types of calendars supported:

  * `month` calendars that mirror the monthly structure
    of the proleptic `Calendrical.Gregorian` calendar but which are
    deemed to start the year in a month other than January.

  * `week` calendars that are defined to have a 52 week
    structure (53 weeks in a long year). These calendars
    can be configured to start or end on the first, last or
    nearest day to the beginning or end of a `Calendrical.Gregorian`
    month.  The main intent behind this structure is to
    have each year start and end on the same day of the
    week with a consistent 13-week quarterly structure than
    enables a more straight forware comparison with
    same-period-last-year financial performance.

  ## The Calendrical behaviour

  A Calendrical calendar implements Elixir's `Calendar` behaviour and
  the eight callbacks of this module beside it, which are its kernel:

  * `c:info/0` is the static facts about the calendar, as
    `t:Calendrical.Info.t/0`: the CLDR calendars that name its months
    and its eras, its epoch, whether it has a year 0, the fewest and the
    most months its years have, the rule its own weeks follow, the
    cycles its years run in, and, for a composite, its members.

  * `c:date_to_iso_days/3` and `c:date_from_iso_days/1` are the spine
    every conversion runs through.

  * `c:leap_month/1` is the position of a year's leap month, or `nil`.

  * `c:written_date/3` is the figures a date is written with, and
    `c:date_from_written_date/3` the date those figures name: a fiscal
    date is written as the Gregorian date it is, a Hebrew date with its
    month's place in the year as ICU writes it.

  * `c:shift/6` and `c:diff/3` are the calendar's arithmetic, under one
    clamping contract.

  Every other answer, from the day of the week to the days of a quarter,
  is derived from the kernel and from the six primitive `Calendar`
  callbacks by `Calendrical.Month`, `Calendrical.Week`,
  `Calendrical.Period` and `Calendrical.Era`, and every calendar carries
  those answers as functions of its own module, so a consumer asks any
  calendar any question and never whether it can. The makers
  (`Calendrical.Calendar`, `Calendrical.Calendar.Shifted`,
  `Calendrical.Calendar.Weeks`, `Calendrical.Calendar.Lunisolar` and
  `Calendrical.Composite`) implement the kernel from their options.

  """

  alias Calendrical.Compiler
  alias Calendrical.Interval

  import Kernel, except: [inspect: 1, inspect: 2]

  # Whether to clamp valid date with plus/3 for
  # years and months (days, weeks dont ever require
  # cercion).
  @default_clamp true

  @typedoc """
  Specifies the type of a calendar.

  A calendar is a module that implements
  the `Calendar` and `Calendrical`
  behaviours. Calendar functions will
  default to `Calendrical.Gregorian`
  in most cases.

  """
  @type calendar :: module() | nil

  @typedoc """
  Specifies the type of a calendar

  """
  @type calendar_type :: :month | :week

  @typedoc """
  All date fields are optional however many functions
  will require the presence of one or more - and
  often all - fields be present.

  """
  @type date :: %{
          optional(:year) => year(),
          optional(:month) => month(),
          optional(:day) => day(),
          optional(:calendar) => calendar(),
          optional(any) => any()
        }

  @typedoc """
  All time fields are optional however many functions
  will require the presence of one or more - and
  often all - fields be present.

  """
  @type time :: %{
          optional(:calendar) => Calendar.calendar(),
          optional(:hour) => Calendar.hour(),
          optional(:microsecond) => Calendar.microsecond(),
          optional(:minute) => Calendar.minute(),
          optional(:second) => Calendar.second(),
          optional(any) => any()
        }

  @typedoc """
  All naive date time fields are optional however many functions
  will require the presence of one or more - and
  often all - fields be present.

  """
  @type naive_date_time :: %{
          optional(:calendar) => calendar(),
          optional(:day) => day(),
          optional(:hour) => Calendar.hour(),
          optional(:microsecond) => Calendar.microsecond(),
          optional(:minute) => Calendar.minute(),
          optional(:month) => month(),
          optional(:second) => Calendar.second(),
          optional(:year) => year(),
          optional(any) => any()
        }

  @typedoc """
  All date time fields are optional however many functions
  will require the presence of one or more - and
  often all - fields be present.

  """
  @type date_time :: %{
          optional(:calendar) => calendar(),
          optional(:day) => day(),
          optional(:hour) => Calendar.hour(),
          optional(:microsecond) => Calendar.microsecond(),
          optional(:minute) => Calendar.minute(),
          optional(:month) => month(),
          optional(:second) => Calendar.second(),
          optional(:std_offset) => Calendar.std_offset(),
          optional(:time_zone) => Calendar.time_zone(),
          optional(:utc_offset) => Calendar.utc_offset(),
          optional(:year) => year(),
          optional(:zone_abbr) => Calendar.zone_abbr(),
          optional(any) => any()
        }

  @typedoc """
  Super type of any date or time.

  """
  @type any_date_time :: date() | time() | naive_date_time() | date_time()

  @typedoc """
  Specifies the year of a date as either
  a positive integer or nil.

  """
  @type era :: non_neg_integer() | nil

  @typedoc """
  Specifies the year of a date as either
  a positive integer or nil.

  """
  @type year :: Calendar.year() | nil

  @typedoc """
  Specifies the month of a date as either
  a positive integer or nil.

  """
  @type month :: Calendar.month() | nil

  @typedoc """
  Specifies the day of a date as either
  a positive integer or nil.

  """
  @type day :: Calendar.day() | nil

  @typedoc """
  Specifies the quarter of year for a calendar date.

  """
  @type quarter :: 1..4

  @typedoc """
  Specifies the quadrimester (third) of year for a calendar date.

  """
  @type quadrimester :: 1..3

  @typedoc """
  Specifies the semester (half) of year for a calendar date.

  """
  @type semester :: 1..2

  @typedoc """
  Specifies the week of year for a calendar date.

  """
  @type week :: pos_integer()

  @typedoc """
  The error a question about a date returns: `:invalid_date` for a date the calendar does not have, or a `Calendrical.MissingFieldsError` for a date missing a field the question needs.

  """
  @type date_error :: {:error, Exception.t()}

  @typedoc """
  Represents the number of days since the
  calendar epoch.

  The Calendar epoch is `0000-01-01`
  in the proleptic gregorian calendar.

  """
  @type iso_day_number :: integer()

  @typedoc """
  Specifies the days of the week as integers.

  Days of the week are encoded as the integers `1` through
  `7` with `1` representing Monday and 7 representing Sunday.

  Note that a calendar can be configured to start
  on any day of the week. `day_of_week` is only a
  way of encoding the days as an integer.

  """
  @type day_of_week :: 1..7

  @typedoc """
  A mapping of a day of the week ordinal to the
  localized string of the name of that day.

  """
  @type day_of_week_to_binary :: {day_of_week, String.t()}

  @typedoc """
  Boolean indicating is this is a leap month

  """
  @type leap_month? :: boolean() | :leap

  @typedoc """
  A traditional lunisolar month: its number in the traditional
  numbering, or that number and `:leap` for a leap month.

  """
  @type traditional_month :: Calendar.month() | {Calendar.month(), :leap}

  @typedoc """
  The precision for date intervals

  """
  @type precision :: :years | :quarters | :months | :weeks | :days

  @typedoc """
  The types of relationship between two Date.Range intervals

  """
  @type interval_relation ::
          :precedes
          | :preceded_by
          | :meets
          | :met_by
          | :overlaps
          | :overlapped_by
          | :finished_by
          | :finishes
          | :contains
          | :during
          | :starts
          | :started_by
          | :equals

  @typedoc """
  The part of a date, time or datetime that can be
  localized.

  """
  @valid_parts [
    :era,
    :cyclic_year,
    :quarter,
    :month,
    :day_of_week,
    :days_of_week,
    :day_period,
    :day_periods
  ]
  type = &Enum.reduce(&1, fn x, acc -> {:|, [], [x, acc]} end)

  @type part :: unquote(type.(@valid_parts))

  @days [1, 2, 3, 4, 5, 6, 7]
  @days_in_a_week Enum.count(@days)
  @valid_precision [:years, :quarters, :months, :weeks, :days]
  @date_periods [:year, :quarter, :month, :week, :day]
  @week_starts [:default, :monday, :tuesday, :wednesday, :thursday, :friday, :saturday, :sunday]
  @default_calendar Calendrical.Gregorian
  @mjd_epoch_in_iso_days 678_941
  @mjd_epoch_in_mjd 678_576
  @unix_epoch_fixed 719_163
  @valid_types [:format, :stand_alone]
  @valid_styles [:wide, :abbreviated, :narrow]

  # Every calendar Calendrical implements that no CLDR calendar type
  # resolves to: those with no CLDR/BCP 47 identifier (Julian and its
  # year-start variants, the reform calendars, NRF, ISO week dates, the
  # Vietnamese and Japanese lunisolar calendars, which share CLDR's
  # `chinese`, and the Bangla calendars, which share CLDR's `indian`), and
  # `iso8601`, which CLDR does define, the Gregorian calendar with ISO
  # 8601's week rules. Localize stays strictly
  # CLDR-compliant and never validates most of these, so Calendrical
  # resolves them here, ahead of the CLDR lookup. Each key is the IXDTF
  # `[u-ca=…]` identifier as an atom, written with hyphens in the suffix
  # (`julian_march25` is `[u-ca=julian-march25]`), as CLDR's
  # `islamic_civil` is `islamic-civil`.
  @additional_calendars %{
    bangla: Calendrical.Bangla,
    bangla_1987: Calendrical.Bangla.Revised1987,
    bangla_2019: Calendrical.Bangla.Revised2019,
    iso8601: Calendrical.ISO,
    iso_week: Calendrical.ISOWeek,
    julian: Calendrical.Julian,
    julian_dec25: Calendrical.Julian.Dec25,
    julian_jan1: Calendrical.Julian.Jan1,
    julian_march1: Calendrical.Julian.March1,
    julian_march25: Calendrical.Julian.March25,
    julian_sept1: Calendrical.Julian.Sept1,
    lunar_japanese: Calendrical.LunarJapanese,
    nrf: Calendrical.NRF,
    reform_england: Calendrical.Reform.England,
    reform_japan: Calendrical.Reform.Japan,
    reform_sweden: Calendrical.Reform.Sweden,
    reform_sweden_transitional: Calendrical.Reform.Sweden.Transitional,
    vietnamese: Calendrical.Vietnamese
  }

  @calendars Localize.SupplementalData.calendars()

  @doc """
  Returns the date a specified positive or negative integer number of
  periods (years, quarters, months, weeks or days) from a
  `{year, month, day}` of this calendar.

  Every calendar answers for each of the five periods. The `:clamp`
  option says whether a month or a day the resulting year or month does
  not have is brought back into it (`true`) or kept as it is counted
  (`false`); where it is not given, the calendar's own default applies.

  A `{year, month, day}` that is no date of the calendar is
  `{:error, %Calendrical.InvalidDateError{}}`, one missing a field a
  `Calendrical.MissingFieldsError`, and a `date_part` other than the five
  a `Calendrical.InvalidPartError`.

  """
  @callback shift(
              year :: year(),
              month :: month() | week(),
              day :: day(),
              date_part :: :years | :quarters | :months | :weeks | :days,
              increment :: integer,
              options :: Keyword.t()
            ) :: {Calendar.year(), Calendar.month(), Calendar.day()} | {:error, Exception.t()}

  @doc """
  Returns the whole number of years, quarters, months, weeks or days
  from one `{year, month, day}` to another, as `shift/6` adds them.

  The count is the largest number of `date_part`s that `shift/6`, clamping
  the day into a shorter month, can add to the earlier date without
  passing the later one; it is negative when `to` is before `from`.

  A `{year, month, day}` that is no date of the calendar is
  `{:error, %Calendrical.InvalidDateError{}}`, one missing a field a
  `Calendrical.MissingFieldsError`, and a `date_part` other than the five
  a `Calendrical.InvalidPartError`.

  """
  @callback diff(
              from :: {year(), month() | week(), day()},
              to :: {year(), month() | week(), day()},
              date_part :: :years | :quarters | :months | :weeks | :days
            ) :: integer() | {:error, Exception.t()}

  @doc """
  Returns the static facts about this calendar, as `t:Calendrical.Info.t/0`.

  The facts are what a calendar is: the CLDR calendars that name its
  months and its eras, its epoch, whether it has a year 0, what its year
  is built of, the fewest and most months a year has, the rule its own
  weeks follow, its cycles, the place it is reckoned at, the lengths its
  months can have, the calendar its dates are parsed in and, for a
  composite, its member calendars. Every calendar Calendrical builds
  answers it.

  """
  @callback info() :: Calendrical.Info.t()

  @doc """
  Returns the position of a year's leap month, or `nil` where the year
  has none.

  It is the one fact the traditional numbering of months rests on: a
  month before the leap month keeps its number, the leap month is
  `{number, :leap}` of the month it follows, and a month after it is
  one less than its position. In a Chinese year whose leap month follows
  month 2 it is 3, so position 3 is `{2, :leap}` and position 4 is 3; in
  a Hebrew leap year it is 6, Adar I, `{5, :leap}`.

  """
  @callback leap_month(year :: year()) :: Calendar.month() | nil

  @doc """
  Returns the figures a date is written with: the year, the month and
  the day a format prints with `y`, `M` and `d`.

  A calendar whose dates are written as its own fields answers them
  unchanged, which is the default every calendar has and what the
  Hebrew calendar answers, as ICU writes a Hebrew month by its place in
  the year. A calendar whose dates are written as another calendar's
  answers that calendar's: a fiscal year that begins in July writes its
  month 1 as `{gregorian_year, 7, day}`, and `Calendrical.Julian.March25`
  writes its month 1 day 1 as `{label_year, 3, 25}`. A lunisolar calendar
  writes a month by its traditional number, `{number, :leap}` for a leap
  month, so that CLDR's numeric leap pattern applies.

  """
  @callback written_date(year :: year(), month :: month(), day :: day()) ::
              {Calendar.year(), traditional_month(), Calendar.day()}

  @doc """
  Returns the date of this calendar that written figures name: the
  inverse of `c:written_date/3`.

  Figures that name no date are `{:error, :invalid_date}`. The reason is
  an atom, not an exception as Calendrical's other functions return,
  because Localize's date parser reads it from every calendar.

  """
  @callback date_from_written_date(
              year :: Calendar.year(),
              month :: traditional_month(),
              day :: Calendar.day()
            ) ::
              {:ok, {Calendar.year(), Calendar.month(), Calendar.day()}}
              # Localize's date parser reads this atom (see c:Calendrical.date_from_written_date/3).
              # credo:disable-for-next-line Calendrical.Credo.ErrorTuple
              | {:error, :invalid_date}

  @doc """
  Returns the ISO day number of a date of this calendar: the count of
  days from Calendrical's epoch that `date_from_iso_days/1` reverses.

  Every calendar's arithmetic runs through this pair, and `use
  Calendrical.Calendar` refuses to compile a calendar without them.

  """
  @callback date_to_iso_days(year :: year(), month :: month(), day :: day()) ::
              iso_day_number()

  @doc """
  Returns the date of this calendar that falls on an ISO day number:
  the reverse of `date_to_iso_days/3`.

  """
  @callback date_from_iso_days(iso_day_number :: iso_day_number()) ::
              {Calendar.year(), Calendar.month(), Calendar.day()}

  alias Localize.LanguageTag

  @doc false
  defguard is_full_date(date)
           when is_map_key(date, :year) and is_map_key(date, :month) and is_map_key(date, :day)

  @doc false
  defguard is_locale_reference(locale) when is_binary(locale) or is_atom(locale)

  @doc false
  def cldr_backend_provider(_config) do
    # No-op: backend provider architecture has been removed.
    # Calendar modules are defined directly, not via backend compilation.
    nil
  end

  @doc false
  def default_clamp do
    @default_clamp
  end

  @doc false
  def default_cldr_calendar do
    default_calendar().cldr_calendar_type()
  end

  @doc """
  Returns the default calendar.

  ### Returns

  * The default calendar module, `Calendrical.Gregorian`.

  ### Examples

      iex> Calendrical.default_calendar()
      Calendrical.Gregorian

  """
  @spec default_calendar :: Calendrical.Gregorian
  def default_calendar do
    @default_calendar
  end

  @doc """
  Returns the calendar module preferred for
  a territory.

  ### Arguments

  * `territory` is any valid ISO3166-2 code as
    an `t:String.t/0` or upcased `atom`.

  ### Returns

  * `{:ok, calendar_module}` or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.calendar_from_territory(:US)
      {:ok, Calendrical.US}

      iex> Calendrical.calendar_from_territory(:IR)
      {:ok, Calendrical.Persian}

      iex> {:error, %Localize.UnknownTerritoryError{}} = Calendrical.calendar_from_territory(:YY)

  ### Notes

  The overwhelming majority of territories have
  `:gregorian` as their first preferred calendar
  and therefore `Calendrical.Gregorian` or
  a derivation of it will be returned for most
  territories.

  A territory that prefers another calendar is given
  that calendar's module: Iran (territory `:IR`) prefers
  the `:persian` calendar, so `Calendrical.Persian` is
  returned, and Thailand (`:TH`) the `:buddhist`
  calendar, so `Calendrical.Buddhist` is.

  """
  @spec calendar_from_territory(atom() | String.t()) ::
          {:ok, calendar()} | {:error, Exception.t()}
  def calendar_from_territory(territory) do
    Calendrical.Preference.calendar_from_territory(territory)
  end

  @doc """
  Returns the calendar module for a locale.

  A locale's `-u-ca-<name>` extension names a CLDR calendar, and its
  calendar module is the one `calendar_from_cldr_calendar_type/1` gives
  that name, refined by the locale where its territory says more than the
  name: `gregory` is the territory's Gregorian calendar, with its weeks,
  and `chinese` in Vietnam is `Calendrical.Vietnamese`. A locale with no
  `-u-ca-` takes the calendar its territory prefers. This is the mapping
  from a language tag's calendar to a calendar module: Localize does not
  depend on Calendrical, so it is Calendrical's to give.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`.

  ### Returns

  * `{:ok, calendar_module}`, or

  * `{:error, exception}` if the locale is not valid. A `-u-ca-` name
    that is not a CLDR calendar's, such as an identifier of
    `additional_calendars/0`, is not valid in a locale.

  ### Examples

      iex> Calendrical.calendar_from_locale("en-US")
      {:ok, Calendrical.US}

      iex> Calendrical.calendar_from_locale("en-GB-u-ca-gregory")
      {:ok, Calendrical.GB}

      iex> Calendrical.calendar_from_locale("fa-IR")
      {:ok, Calendrical.Persian}

      iex> Calendrical.calendar_from_locale("fa-IR-u-ca-gregory")
      {:ok, Calendrical.IR}

      iex> Calendrical.calendar_from_locale("en-u-ca-hebrew")
      {:ok, Calendrical.Hebrew}

      iex> Calendrical.calendar_from_locale("vi-u-ca-chinese")
      {:ok, Calendrical.Vietnamese}

      iex> {:error, %Localize.InvalidLocaleError{}} =
      ...>   Calendrical.calendar_from_locale("en-u-ca-julian")

  """
  @spec calendar_from_locale(LanguageTag.t() | String.t() | atom()) ::
          {:ok, calendar()} | {:error, Exception.t()}
  def calendar_from_locale(%LanguageTag{} = locale) do
    Calendrical.Preference.calendar_from_locale(locale)
  end

  def calendar_from_locale(locale) when is_locale_reference(locale) do
    with {:ok, locale} <- Localize.validate_locale(locale) do
      Calendrical.Preference.calendar_from_locale(locale)
    end
  end

  def calendar_from_locale(other) do
    {:error, Localize.InvalidLocaleError.exception(locale_id: other)}
  end

  @doc """
  Creates a new proleptic Gregorian calendar based upon the
  provided configuration.

  If a module exists with the `calendar_module` name then it
  is returned, not recreated.

  ### Arguments

  * `calendar_module` is an atom representing the module
    name of the created calendar.

  * `calendar_type` is an atom of either `:month` or
    `:week` indicating which type of calendar is to
    be created.

  * `config` is a Keyword list defining the configuration
    of the calendar.

  ### Options

  A `:month` calendar takes the options of `Calendrical.Calendar.Shifted`:

  * `:base` is the calendar of months the year is cut from, `Calendrical.Gregorian` by default.

  * `:year_begins` is `{month, day}` of the base calendar the year begins on, `{1, 1}` by default.

  * `:year_number` is the base year the year takes its number from: `:beginning`, `:ending` or `:majority`, the default.

  * `:written_year` is the year a date is written with, `:base` by default, or `:label`.

  * `:weeks` is the calendar's own week rule, `[first_day: 1, min_days_in_first_week: 1]` by default, or `:from_first_day`.

  * `:cldr_calendar_type`, `:era_calendar_type`, `:parsing_calendar` and `:years_in_cycle` are facts for `c:Calendrical.info/0`.

  A `:week` calendar takes the options of `Calendrical.Calendar.Weeks`:

  * `:pattern` is the weeks in the three months of a quarter, `[4, 5, 4]` by default.

  * `:year_begins` is `{weekday, :on_or_before, {month, day}}`, or `:year_ends` is `{weekday, :on_or_after, {month, day}}` or `{weekday, :nearest, {month, last_day}}`; the default is `{:monday, :on_or_before, {1, 1}}`.

  * `:year_number` is the Gregorian year the year takes its number from, `:majority` by default.

  * `:cldr_calendar_type` is the CLDR calendar that names the months, `:gregorian` by default.

  ### Returns

  * `{:ok, module}` where `module` is the calendar module that
    conforms to the `Calendar` and `Calendrical` behaviours. The
    call is idempotent: if the calendar already exists it is
    returned unchanged.

  * `{:error, exception}` if the options are not valid, a
    `Calendrical.InvalidOptionValueError` if `calendar_type` is neither
    `:month` nor `:week`, a `Calendrical.InvalidCalendarModuleError` if
    `calendar_module` names a module that exists and is not a calendar,
    or a `Calendrical.InvalidArgumentError` if it is not a module name.

  ### Examples

  The [ISO week calendar](https://en.wikipedia.org/wiki/ISO_week_date)
  is a calendar of weeks whose year begins on the Monday on or before
  4 January:

      iex> {:ok, calendar} =
      ...>   Calendrical.new(MyISOWeek, :week, year_begins: {:monday, :on_or_before, {1, 4}})
      iex> calendar.date_from_iso_days(Date.to_gregorian_days(~D[2026-01-01]))
      {2026, 1, 4}

  A fiscal year beginning in October, numbered by the year it ends in:

      iex> {:ok, calendar} = Calendrical.new(Fiscal, :month, year_begins: {10, 1})
      iex> calendar.date_from_iso_days(Date.to_gregorian_days(~D[2025-10-01]))
      {2026, 1, 1}

  Note that `Calendrical.ISOWeek` is included as part of this
  library.

  """
  @spec new(module(), calendar_type(), Keyword.t()) ::
          {:ok, calendar()} | {:error, Exception.t()}

  def new(calendar_module, calendar_type, config)
      when is_atom(calendar_module) and calendar_type in [:week, :month] do
    cond do
      calendar_module?(calendar_module) -> {:ok, calendar_module}
      Code.ensure_loaded?(calendar_module) -> loaded_calendar(calendar_module)
      true -> Compiler.create_calendar(calendar_module, calendar_type, config)
    end
  end

  def new(calendar_module, calendar_type, _config) when is_atom(calendar_module) do
    {:error,
     Calendrical.InvalidOptionValueError.exception(
       option: :calendar_type,
       value: calendar_type,
       maker: nil
     )}
  end

  def new(calendar_module, _calendar_type, _config) do
    {:error, invalid_argument(:new, 3, :calendar_module, calendar_module)}
  end

  @doc """
  Returns a calendar configured according to
  the preferences defined for a territory.

  ### Arguments

  * `territory` is any valid ISO3166-2 code as
    an `t:String.t/0` or upcased `atom`.

  * `config` is a Keyword list defining the configuration
    of the calendar. The default is `[]`.

  ### Options

  * The options of a `:month` calendar of `Calendrical.new/3`:
    `:base`, `:year_begins`, `:year_number`, `:written_year`, `:weeks`,
    `:cldr_calendar_type`, `:era_calendar_type`, `:parsing_calendar` and
    `:years_in_cycle`. The territory's own week rule is the default
    `:weeks`.

  ### Returns

  * `{:ok, calendar_module}` or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.calendar_for_territory(:US)
      {:ok, Calendrical.US}

      iex> {:error, %Localize.UnknownTerritoryError{}} = Calendrical.calendar_for_territory(:YY)

  """
  @spec calendar_for_territory(atom() | String.t(), Keyword.t()) ::
          {:ok, calendar()} | {:error, Exception.t()}
  def calendar_for_territory(territory, config \\ []) do
    with {:ok, territory} <- Localize.validate_territory(territory),
         {:ok, first_day} <- first_day_for_territory(territory),
         {:ok, min_days} <- min_days_for_territory(territory) do
      calendar_name = Module.concat(__MODULE__, territory)

      weeks =
        config
        |> Keyword.get(:weeks, [])
        |> Keyword.put_new(:first_day, first_day)
        |> Keyword.put_new(:min_days_in_first_week, min_days)

      config = Keyword.put(config, :weeks, weeks)

      cond do
        default_calendar_options?(config) -> {:ok, Calendrical.default_calendar()}
        calendar_module?(calendar_name) -> {:ok, calendar_name}
        true -> Compiler.create_calendar(calendar_name, :month, config)
      end
    end
  end

  @doc """
  Returns a boolean indicating if a module
  is a `Calendrical` module.

  A calendar is a module that implements Elixir's `Calendar` behaviour
  and the `Calendrical` behaviour, and says so with `@behaviour`. That
  is all that is asked of it here: what the module then answers for
  each callback is its author's to keep.

  ### Arguments

  * `module` is any module name as an `atom`. Any other term is
    not a calendar module.

  ### Returns

  * `true` if `module` is a calendar module that implements the
    `Calendar` and `Calendrical` behaviours, otherwise `false`.

  ### Examples

      iex> Calendrical.calendar_module?(Calendrical.Gregorian)
      true

      iex> Calendrical.calendar_module?(Calendar.ISO)
      false

      iex> Calendrical.calendar_module?(Enum)
      false

      iex> Calendrical.calendar_module?(42)
      false

  """
  @spec calendar_module?(term()) :: boolean()
  def calendar_module?(module) when is_atom(module) do
    answer =
      Calendrical.YearCache.fetch_ok({:calendar_module, module}, fn ->
        calendar_behaviours(module)
      end)

    match?({:ok, true}, answer)
  end

  def calendar_module?(_other) do
    false
  end

  # A module found to be a calendar is one for as long as it is loaded, so
  # its answer is kept in `Calendrical.YearCache`. One that is no calendar
  # answers `false`, which is not kept, and is asked each time: a calendar
  # created at runtime is none until it is created.
  defp calendar_behaviours(module) do
    if Code.ensure_loaded?(module) and Calendrical.Base.Common.calendar_behaviours?(module) do
      {:ok, true}
    else
      false
    end
  end

  # Whether options for a month calendar describe the default calendar: a
  # year begun on 1 January with the default calendar's own week rule.
  defp default_calendar_options?(config) do
    weeks = Keyword.get(config, :weeks, [])

    match?([], Keyword.delete(config, :weeks)) and is_list(weeks) and
      Calendrical.Info.week_rule(
        Keyword.get(weeks, :first_day, 1),
        Keyword.get(weeks, :min_days_in_first_week, 1)
      ) == Calendrical.default_calendar().info().weeks
  end

  @doc """
  Converts a date or a date range to another calendar.

  If the argument is a `t:Calendar.date/0`, `Date.convert/2` is used to
  do the conversion.

  If the argument is a `t:Date.Range.t/0` then `Date.convert/2` is
  applied to the start and end of the range and a new range returned.

  ### Arguments

  * `date_or_range` is any `t:Calendar.date/0` or `t:Date.Range.t/0`.

  * `calendar` is any valid calendar module.

  ### Returns

  * `{:ok, converted_date_or_range}` or

  * `{:error, %Calendrical.IncompatibleCalendarError{}}` where the two
    calendars begin their days at different times.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.convert(~D[2024-06-01], Calendrical.Hebrew)
      {:ok, ~D[5784-09-24 Calendrical.Hebrew]}

      iex> Calendrical.convert(Date.range(~D[2024-06-01], ~D[2024-06-03]), Calendrical.Persian)
      {:ok, Date.range(~D[1403-03-12 Calendrical.Persian], ~D[1403-03-14 Calendrical.Persian])}

  """
  @spec convert(Date.t() | Date.Range.t(), Calendar.calendar()) ::
          {:ok, Date.t() | Date.Range.t()} | {:error, Exception.t()}

  def convert(%Date{} = date, calendar) do
    with {:ok, _calendar} <- validate_calendar(calendar) do
      convert_date(date, calendar)
    end
  end

  def convert(%Date.Range{first: first, last: last, step: step}, calendar) do
    with {:ok, _calendar} <- validate_calendar(calendar),
         {:ok, new_first} <- convert_date(first, calendar),
         {:ok, new_last} <- convert_date(last, calendar) do
      {:ok, Date.range(new_first, new_last, step)}
    end
  end

  def convert(date, _calendar) do
    {:error, invalid_argument(:convert, 2, :date, date)}
  end

  @doc false
  # `Date.convert/2`, answering a conversion between calendars whose days
  # begin at different times with an exception rather than its atom.
  def convert_date(date, calendar) do
    case Date.convert(date, calendar) do
      {:ok, converted} ->
        {:ok, converted}

      {:error, :incompatible_calendars} ->
        {:error,
         Calendrical.IncompatibleCalendarError.exception(
           from: date.calendar,
           to: calendar,
           reason: :day_rollover
         )}
    end
  end

  @doc """
  Parses a locale-formatted string as a date, time, datetime, or date range —
  whichever matches. Delegates to `Localize.DateTime.Parser.parse/2`.

  Useful when the input shape is not known up-front (e.g. a single
  text field that may carry any of `"2026-05-16"`,
  `"14:30"`, `"May 16, 2026 2:30 PM"`, or
  `"May 5 – May 10, 2026"`). The caller pattern-matches on the
  returned struct to discover which kind of value was parsed.

  Sub-parsers are tried in this order:

  1. **Interval** (only when an interval-shaped separator is
     present) — `Calendrical.Date.parse_range/2`.

  2. **Date** — `Calendrical.Date.parse/2`.

  3. **Time** — `Calendrical.Time.parse/2`.

  4. **DateTime** — `Calendrical.DateTime.parse/2`.

  The first sub-parser to return `{:ok, _}` wins; the order runs
  from the most to the least structurally distinctive input shape.

  ### Arguments

  * `input` is the raw user input string.

  * `options` is a keyword list of options.

  ### Options

  Forwarded to each sub-parser. Notable keys:

  * `:locale` — the locale to interpret the string under.
    Defaults to `Localize.get_locale/0`.

  * `:calendar` — the calendar module the input is read in and the result is returned in, such as `Calendar.ISO` (the default) or `Calendrical.Hebrew`. A CLDR calendar name such as `:hebrew` returns `Localize.UnknownCalendarError`.

  * `:reference_date` — the "today" anchor for two-digit-year
    pivoting and partial-date inheritance.

  * `:allow_inverted` — applies to interval parsing only.

  * `:as` — `:struct` (default) returns the appropriate
    struct (`Date`, `Time`, `NaiveDateTime`, `DateTime`, or
    `Date.Range`). `:map` returns a bare field map
    containing only what the input actually supplied — useful
    when a downstream library needs the unresolved partial
    rather than a struct with synthesised defaults. See the
    individual `Calendrical.Date.parse/2`,
    `Calendrical.Time.parse/2`, and
    `Calendrical.DateTime.parse/2` docs for the map shapes.

  ### Returns

  * `{:ok, value}` where `value` is one of `t:Date.t/0`,
    `t:Time.t/0`, `t:NaiveDateTime.t/0`, `t:DateTime.t/0`, or
    `t:Date.Range.t/0` (struct mode), or a field map / a
    `{from_map, to_map}` tuple (map mode).

  * `{:error, Localize.DateTimeParseError.t()}` when every sub-parser
    failed. The exception's `:attempts` field carries the
    `{kind, exception}` pairs from each attempt, in order.

  * `{:error, Localize.InvalidValueError.t()}` when `input` is not a string or an option is malformed.

  * `{:error, %Calendrical.RemovedOptionError{}}` for the
    `:return_calendar` option, which was removed in 2.0.

  ### Examples

      iex> Calendrical.parse("2026-05-16", locale: :en)
      {:ok, ~D[2026-05-16]}

      iex> Calendrical.parse("14:30", locale: :en)
      {:ok, ~T[14:30:00]}

      iex> Calendrical.parse("2026-05-16T14:30:00", locale: :en)
      {:ok, ~N[2026-05-16 14:30:00]}

      iex> {:ok, range} = Calendrical.parse("2026-05-05 – 2026-05-10", locale: :en)
      iex> {range.first, range.last}
      {~D[2026-05-05], ~D[2026-05-10]}

      iex> Calendrical.parse("May 5", locale: :en, as: :map)
      {:ok, %{calendar: Calendar.ISO, month: 5, day: 5}}

      iex> Calendrical.parse("11 am", locale: :en, as: :map)
      {:ok, %{hour: 11}}

  """
  @spec parse(String.t(), Keyword.t()) ::
          {:ok,
           Date.t()
           | Time.t()
           | NaiveDateTime.t()
           | DateTime.t()
           | Date.Range.t()
           | map()
           | {map(), map()}}
          | {:error, Exception.t()}
  def parse(input, options \\ []) do
    with :ok <- Calendrical.Parse.refuse_removed_options(options),
         do: Localize.DateTime.Parser.parse(input, options)
  end

  @doc """
  Formats a date, time or datetime with `Calendar.strftime/3`, naming its
  month, day of the week and day period in a locale.

  The month and the day of the week are named from the date, as
  `Localize.Calendar.localize/3` names them, not from its fields: a
  Hebrew month by its year, a Chinese leap month as a leap month, a
  fiscal calendar's month by the month of the year it is, a calendar of
  weeks' week by the month it falls in, and the day by the day it is,
  whichever day the calendar's weeks begin on.

  See `Calendar.strftime/3` for the format string.

  ### Arguments

  * `value` is a `t:Date.t/0`, `t:Time.t/0`, `t:NaiveDateTime.t/0` or
    `t:DateTime.t/0` in any calendar.

  * `format` is a `Calendar.strftime/3` format string.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * Every option of `Calendar.strftime/3` (`:preferred_date`,
    `:preferred_time`, `:preferred_datetime`, `:month_names` and the
    other name callbacks). A name callback given here replaces the
    localized one.

  ### Returns

  * `{:ok, string}`, or

  * `{:error, exception}` if the locale is not valid, or `value`,
    `format` or an option cannot be formatted, or a name the format
    needs cannot be found for `value`.

  ### Examples

      iex> {:ok, israel} = Calendrical.calendar_for_territory(:IL)
      iex> Calendrical.strftime(Date.convert!(~D[2025-01-26], israel), "%a", locale: :he)
      {:ok, "יום א׳"}

      iex> Calendrical.strftime(Date.new!(5779, 7, 1, Calendrical.Hebrew), "%A %B", locale: :en)
      {:ok, "Friday Adar II"}

      iex> Calendrical.strftime(~D[2019-11-03], "%x", locale: :fr, preferred_date: "%A %d %B %Y")
      {:ok, "dimanche 03 novembre 2019"}

  """
  @spec strftime(any_date_time(), String.t(), Keyword.t()) ::
          {:ok, String.t()} | {:error, Exception.t()}
  def strftime(value, format, options \\ []) do
    with :ok <- validate_strftime_options(options),
         {:ok, locale} <-
           Localize.validate_locale(Keyword.get(options, :locale, Localize.get_locale())) do
      format_strftime(value, format, locale, Keyword.drop(options, [:locale, :calendar]))
    end
  end

  @doc """
  Formats a date, time or datetime with `Calendar.strftime/3`, naming its
  month, day of the week and day period in a locale, or raises.

  ### Arguments

  * `value` is a `t:Date.t/0`, `t:Time.t/0`, `t:NaiveDateTime.t/0` or
    `t:DateTime.t/0` in any calendar.

  * `format` is a `Calendar.strftime/3` format string.

  * `options` is a keyword list of options.

  ### Options

  * The options of `strftime/3`.

  ### Returns

  * The formatted string, or

  * raises the exception `strftime/3` returns.

  ### Examples

      iex> {:ok, israel} = Calendrical.calendar_for_territory(:IL)
      iex> Calendrical.strftime!(Date.convert!(~D[2025-01-26], israel), "%A", locale: :en)
      "Sunday"

  """
  @spec strftime!(any_date_time(), String.t(), Keyword.t()) :: String.t()
  def strftime!(value, format, options \\ []) do
    case strftime(value, format, options) do
      {:ok, string} -> string
      {:error, exception} -> raise exception
    end
  end

  defp validate_strftime_options(options) do
    if Keyword.keyword?(options) do
      :ok
    else
      {:error, Calendrical.InvalidOptionValueError.exception(option: :options, value: options)}
    end
  end

  # `Calendar.strftime/3` raises on a value, format or option it cannot
  # format, and the name callbacks raise when a name cannot be found; both
  # are answered as errors.
  defp format_strftime(value, format, locale, strftime_options) do
    calendar =
      if is_map(value) do
        Map.get(value, :calendar)
      else
        nil
      end

    names =
      [locale: locale, calendar: calendar]
      |> strftime_options!()
      |> Keyword.merge(date_names(value, locale))

    format = named_numeric_format(format, value)

    {:ok, Calendar.strftime(value, format, Keyword.merge(names, strftime_options))}
  rescue
    exception -> {:error, exception}
  end

  # `Calendar.strftime/3` writes `%d`, `%m`, `%Y` and `%y` from the date's
  # fields, which name the date only where the calendar's dates are written
  # as its own. Every calendar says which day names a date
  # (`cardinal_day/3`), which number its month is written with
  # (`numeric_month/3`) and which year (`cardinal_year/3`): the fields
  # themselves in most; the named day and month in a Julian year-start
  # variant, whose months are counted from the new-year day; and the
  # Gregorian date in a fiscal calendar, so `%d %B %Y` stays one date. `%%`
  # is kept literal, and the padding modifiers (`%-d`, `%_m`, `%03d`) are
  # honoured.
  defp named_numeric_format(format, %{year: year, month: month, day: day} = value)
       when is_binary(format) and is_integer(year) and is_integer(month) and is_integer(day) do
    case validate_calendar(Map.get(value, :calendar)) do
      {:ok, calendar} -> numeric_fields_as_written(format, calendar, year, month, day)
      {:error, _no_calendar} -> format
    end
  end

  defp named_numeric_format(format, _value) do
    format
  end

  defp numeric_fields_as_written(format, calendar, year, month, day) do
    written = %{
      "d" => calendar.cardinal_day(year, month, day),
      "m" => calendar.numeric_month(year, month, day),
      "Y" => calendar.cardinal_year(year, month, day)
    }

    if written == %{"d" => day, "m" => month, "Y" => year} do
      format
    else
      format
      |> String.split("%%")
      |> Enum.map_join("%%", &replace_numeric_fields(&1, written))
    end
  end

  # `%y` is the last two digits of the year `%Y` writes, as
  # `Calendar.strftime/3` writes them.
  defp replace_numeric_fields(format, written) do
    Regex.replace(~r/%([-_0]?\d*)([dmYy])/, format, fn _full, modifiers, field ->
      case field do
        "y" -> pad_numeric_field(written["Y"] |> rem(100) |> abs(), modifiers, 2)
        "Y" -> pad_numeric_field(written["Y"], modifiers, 4)
        field -> pad_numeric_field(written[field], modifiers, 2)
      end
    end)
  end

  defp pad_numeric_field(number, "-" <> _width, _default_width) do
    Integer.to_string(number)
  end

  defp pad_numeric_field(number, "_" <> width, default_width) do
    pad_signed(number, field_width(width, default_width), " ")
  end

  defp pad_numeric_field(number, width, default_width) do
    pad_signed(number, field_width(width, default_width), "0")
  end

  defp pad_signed(number, width, padding) when number < 0 do
    "-" <> String.pad_leading(Integer.to_string(-number), width, padding)
  end

  defp pad_signed(number, width, padding) do
    String.pad_leading(Integer.to_string(number), width, padding)
  end

  defp field_width("", default_width) do
    default_width
  end

  defp field_width("0" <> width, default_width) do
    field_width(width, default_width)
  end

  defp field_width(width, default_width) do
    case Integer.parse(width) do
      {parsed, ""} -> parsed
      _not_a_width -> default_width
    end
  end

  # `Calendar.strftime/3` passes the name callbacks the month field and the
  # calendar's own day of the week, which name a month or a day only where
  # they are the CLDR month and the ISO day. The date names them itself.
  defp date_names(%{year: year, month: month, day: day} = date, locale)
       when is_integer(year) and is_integer(month) and is_integer(day) do
    [
      month_names: fn _month -> date_name!(date, :month, locale, :wide) end,
      abbreviated_month_names: fn _month -> date_name!(date, :month, locale, :abbreviated) end,
      day_of_week_names: fn _day -> date_name!(date, :day_of_week, locale, :wide) end,
      abbreviated_day_of_week_names: fn _day ->
        date_name!(date, :day_of_week, locale, :abbreviated)
      end
    ]
  end

  # A partial date's month is named from the date as a whole date's is; a
  # day of the week needs the whole date.
  defp date_names(%{month: month, calendar: calendar} = date, locale)
       when is_integer(month) and is_atom(calendar) do
    [
      month_names: fn _month -> date_name!(date, :month, locale, :wide) end,
      abbreviated_month_names: fn _month -> date_name!(date, :month, locale, :abbreviated) end
    ]
  end

  defp date_names(_time, _locale) do
    []
  end

  defp date_name!(date, part, locale, style) do
    case Localize.Calendar.localize(date, part, locale: locale, style: style) do
      {:ok, name} -> name
      {:error, exception} -> raise exception
    end
  end

  @doc """
  Returns a keyword list of options than can be applied to
  `Calendar.strftime/3`.

  `strftime_options!` returns a keyword list than can be used as
  options to return localised names for days, months and am/pm.

  `Calendar.strftime/3` passes the name callbacks the month field and
  the calendar's own number for the day of the week, so these options
  name them by those numbers. That is right for a calendar whose month
  field is the CLDR month and whose weeks begin on Monday, and wrong
  for the Hebrew and lunisolar calendars, fiscal and week calendars,
  and calendars whose weeks begin on another day. `strftime/3` names
  the month and the day from the date and is right for every calendar.

  ### Arguments

  * `options` is a keyword list of options. The default is `[]`.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `:calendar` is a calendar module. The default is
    `Calendrical.Gregorian`. A CLDR calendar type such as `:gregorian`
    is not a calendar module and raises.

  ### Returns

  * A keyword list of the functions `Calendar.strftime/3` takes for
    `:am_pm_names`, `:month_names`, `:abbreviated_month_names`,
    `:day_of_week_names` and `:abbreviated_day_of_week_names`.

  Raises an exception if the locale is not known or the calendar is
  not a calendar module.

  ### Examples

      iex> options = Calendrical.strftime_options!(locale: "en")
      iex> Keyword.keys(options)
      [:am_pm_names, :month_names, :abbreviated_month_names, :day_of_week_names, :abbreviated_day_of_week_names]

      iex> Calendar.strftime(~D[2025-01-26], "%a",
      ...>   Calendrical.strftime_options!(locale: "en"))
      "Sun"

  """
  @spec strftime_options!(Keyword.t()) :: Keyword.t()
  def strftime_options!(options \\ []) do
    case strftime_name_options(options) do
      {:ok, name_options} -> name_options
      {:error, exception} -> raise exception
    end
  end

  defp strftime_name_options(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    calendar = Keyword.get(options, :calendar, @default_calendar)

    with {:ok, calendar} <- validate_calendar(calendar),
         {:ok, locale} <- Localize.validate_locale(locale),
         {:ok, day_periods} <- Localize.Calendar.day_periods(locale, calendar),
         {:ok, months} <- Localize.Calendar.months(locale, calendar),
         {:ok, days} <- Localize.Calendar.days(locale, calendar) do
      {:ok,
       [
         am_pm_names: fn period ->
           get_in(day_periods, [:format, :abbreviated, period, :default]) ||
             get_in(day_periods, [:format, :abbreviated, period])
         end,
         month_names: fn month -> get_in(months, [:format, :wide, month]) end,
         abbreviated_month_names: fn month -> get_in(months, [:format, :abbreviated, month]) end,
         day_of_week_names: fn day -> get_in(days, [:format, :wide, day]) end,
         abbreviated_day_of_week_names: fn day -> get_in(days, [:format, :abbreviated, day]) end
       ]}
    end
  end

  @doc """
  Returns the cardinal day number representing
  Monday.

  ### Returns

  * `1`.

  ### Examples

      iex> Calendrical.monday()
      1

  """
  @spec monday :: 1
  def monday do
    1
  end

  @doc """
  Returns the cardinal day number representing
  Tuesday.

  ### Returns

  * `2`.

  ### Examples

      iex> Calendrical.tuesday()
      2

  """
  @spec tuesday :: 2
  def tuesday do
    2
  end

  @doc """
  Returns the cardinal day number representing
  Wednesday.

  ### Returns

  * `3`.

  ### Examples

      iex> Calendrical.wednesday()
      3

  """
  @spec wednesday :: 3
  def wednesday do
    3
  end

  @doc """
  Returns the cardinal day number representing
  Thursday.

  ### Returns

  * `4`.

  ### Examples

      iex> Calendrical.thursday()
      4

  """
  @spec thursday :: 4
  def thursday do
    4
  end

  @doc """
  Returns the cardinal day number representing
  Friday.

  ### Returns

  * `5`.

  ### Examples

      iex> Calendrical.friday()
      5

  """
  @spec friday :: 5
  def friday do
    5
  end

  @doc """
  Returns the cardinal day number representing
  Saturday.

  ### Returns

  * `6`.

  ### Examples

      iex> Calendrical.saturday()
      6

  """
  @spec saturday :: 6
  def saturday do
    6
  end

  @doc """
  Returns the cardinal day number representing
  Sunday.

  ### Returns

  * `7`.

  ### Examples

      iex> Calendrical.sunday()
      7

  """
  @spec sunday :: 7
  def sunday do
    7
  end

  @doc """
  Returns the first date of a `year`
  in a `calendar`.

  ### Arguments

  * `year` is any year.

  * `calendar` is any module that implements
    the `Calendar` and `Calendrical`
    behaviours.

  ### Returns

  * a `t:Calendar.date/0`  or

  * `{:error, %Calendrical.InvalidDateError{}}` for a date the calendar
    does not have.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.first_day_of_year(2019, Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 1, month: 1, year: 2019}

      iex> Calendrical.first_day_of_year(2019, Calendrical.NRF)
      %Date{calendar: Calendrical.NRF, day: 1, month: 1, year: 2019}

      iex> Calendrical.first_day_of_year(1700, Calendrical.Julian.March25)
      ~D[1700-01-01 Calendrical.Julian.March25]

  """
  @spec first_day_of_year(year :: year(), calendar :: calendar()) ::
          Date.t() | {:error, Exception.t()}

  def first_day_of_year(year, calendar) do
    with {:ok, _calendar} <- validate_calendar(calendar),
         {:ok, first, _last} <- year_days(year, calendar) do
      date_at(first, calendar)
    end
  end

  # The first and last days of a calendar's year, in ISO days: those of its
  # own `year/1`, since a year need not begin on the first day of a first
  # month, nor end in a twelfth. `Calendar.ISO` has no `year/1`, and its
  # year is the Gregorian calendar's.
  defp year_days(year, Calendar.ISO) do
    year_days(year, Calendrical.Gregorian)
  end

  defp year_days(year, calendar) do
    Calendrical.Base.Common.year_days(calendar, year)
  end

  # A day of a year as the calendar wrote it. In a composite calendar that
  # is the date the calendar in effect on the day gives it, even where the
  # date is another day's: England wrote 24 March 1156, the last day of its
  # 1155, as 24 March 1155. A shift or conversion that reaches such a day
  # answers the next day that has a date of its own instead.
  defp date_at(iso_days, calendar) do
    Calendrical.Base.Common.date_at(calendar, iso_days)
  end

  @doc """
  Returns the first date of a `year`
  for a `t:Calendar.date/0`.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * a `t:Calendar.date/0`  or

  * `{:error, %Calendrical.InvalidDateError{}}` for a date the calendar
    does not have.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex>  Calendrical.first_day_of_year(~D[2019-12-01])
      ~D[2019-01-01]

  """
  @spec first_day_of_year(date :: date()) :: Date.t() | {:error, Exception.t()}

  def first_day_of_year(%Date{year: year, calendar: calendar}) do
    first_day_of_year(year, calendar)
  end

  def first_day_of_year(date) do
    with {:ok, {year, _month, _day, calendar}} <- extract_date(date, :first_day_of_year) do
      first_day_of_year(year, calendar)
    end
  end

  @doc """
  Returns the last date of a `year`
  for a `calendar`.

  ### Arguments

  * `year` is any year.

  * `calendar` is any module that implements
    the `Calendar` and `Calendrical`
    behaviours.

  ### Returns

  * a `t:Calendar.date/0`  or

  * `{:error, %Calendrical.InvalidDateError{}}` for a date the calendar
    does not have.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.last_day_of_year(2019, Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 31, month: 12, year: 2019}

      iex> Calendrical.last_day_of_year(2019, Calendrical.NRF)
      %Date{calendar: Calendrical.NRF, day: 28, month: 12, year: 2019}

      iex> Calendrical.last_day_of_year(5786, Calendrical.Hebrew)
      ~D[5786-12-29 Calendrical.Hebrew]

  """
  @spec last_day_of_year(year :: year(), calendar :: calendar()) ::
          Date.t() | {:error, Exception.t()}

  def last_day_of_year(year, calendar) do
    with {:ok, _calendar} <- validate_calendar(calendar),
         {:ok, _first, last} <- year_days(year, calendar) do
      date_at(last, calendar)
    end
  end

  @doc """
  Returns the last date of a `year`
  for a `t:Calendar.date/0`.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * a `t:Calendar.date/0`  or

  * `{:error, %Calendrical.InvalidDateError{}}` for a date the calendar
    does not have.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex>  Calendrical.last_day_of_year(~D[2019-01-01])
      ~D[2019-12-31]

  """
  @spec last_day_of_year(date :: date()) :: Date.t() | {:error, Exception.t()}

  def last_day_of_year(%Date{year: year, calendar: calendar}) do
    last_day_of_year(year, calendar)
  end

  def last_day_of_year(date) do
    with {:ok, {year, _month, _day, calendar}} <- extract_date(date, :last_day_of_year) do
      last_day_of_year(year, calendar)
    end
  end

  @doc """
  Returns the gregorian date of the first day of a `year`
  for a `calendar`.

  ### Arguments

  * `year` is any integer year number.

  * `calendar` is any module that implements the `Calendar` and
    `Calendrical` behaviours or `Calendar.ISO`.

  ### Returns

  * The `t:Date.t/0` of the first day of the year: in
    `Calendrical.Gregorian` for a `year` and `calendar`, and in the
    date's own calendar for a date.

  * `{:error, %Calendrical.InvalidDateError{}}` if the calendar has no such year.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.first_gregorian_day_of_year(2019, Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 1, month: 1, year: 2019}

      iex> Calendrical.first_gregorian_day_of_year(2019, Calendrical.NRF)
      %Date{calendar: Calendrical.Gregorian, day: 3, month: 2, year: 2019}

      iex> Calendrical.first_gregorian_day_of_year(~D[2019-12-01])
      ~D[2019-01-01]

  """
  @spec first_gregorian_day_of_year(date()) :: Date.t() | {:error, Exception.t()}

  def first_gregorian_day_of_year(%Date{year: year, calendar: Calendar.ISO}) do
    year
    |> first_gregorian_day_of_year(Calendrical.Gregorian)
    |> coerce_iso_calendar()
  end

  def first_gregorian_day_of_year(date) do
    with {:ok, {year, _month, _day, calendar}} <- extract_date(date, :first_gregorian_day_of_year) do
      first_gregorian_day_of_year(year, calendar)
    end
  end

  @doc """
  Returns the gregorian date of the first day of a `year`
  for a `calendar`.

  ### Arguments

  * `year` is any integer year number.

  * `calendar` is any module that implements the `Calendar` and
    `Calendrical` behaviours or `Calendar.ISO`.

  ### Returns

  * A `t:Date.t/0` in the `Calendrical.Gregorian` calendar or

  * `{:error, %Calendrical.InvalidDateError{}}`.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.first_gregorian_day_of_year(2019, Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 1, month: 1, year: 2019}

      iex> Calendrical.first_gregorian_day_of_year(2019, Calendrical.NRF)
      %Date{calendar: Calendrical.Gregorian, day: 3, month: 2, year: 2019}

      iex> Calendrical.first_gregorian_day_of_year(5786, Calendrical.Hebrew)
      ~D[2025-09-23 Calendrical.Gregorian]

  """
  @spec first_gregorian_day_of_year(year(), calendar()) ::
          Date.t() | {:error, Exception.t()}
  def first_gregorian_day_of_year(year, calendar) do
    with {:ok, _calendar} <- validate_calendar(calendar),
         {:ok, first, _last} <- year_days(year, calendar) do
      date_at(first, Calendrical.Gregorian)
    end
  end

  @doc """
  Returns the gregorian date of the last day of a `year`
  for a `calendar`.

  ### Arguments

  * `year` is any integer year number or a `t:date/0`.

  * `calendar` is any module that implements the `Calendar` and
    `Calendrical` behaviours or `Calendar.ISO`.

  ### Returns

  * The `t:Date.t/0` of the last day of the year: in
    `Calendrical.Gregorian` for a `year` and `calendar`, and in the
    date's own calendar for a date.

  * `{:error, %Calendrical.InvalidDateError{}}` if the calendar has no such year.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.last_gregorian_day_of_year(2019, Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 31, month: 12, year: 2019}

      iex> Calendrical.last_gregorian_day_of_year(2019, Calendrical.NRF)
      %Date{calendar: Calendrical.Gregorian, day: 1, month: 2, year: 2020}

      iex> Calendrical.last_gregorian_day_of_year(~D[2019-12-01])
      ~D[2019-12-31]

  """
  @spec last_gregorian_day_of_year(date()) :: Date.t() | {:error, Exception.t()}

  def last_gregorian_day_of_year(%Date{year: year, calendar: Calendar.ISO}) do
    year
    |> last_gregorian_day_of_year(Calendrical.Gregorian)
    |> coerce_iso_calendar()
  end

  def last_gregorian_day_of_year(date) do
    with {:ok, {year, _month, _day, calendar}} <- extract_date(date, :last_gregorian_day_of_year) do
      last_gregorian_day_of_year(year, calendar)
    end
  end

  @doc """
  Returns the gregorian date of the last day of a `year`
  for a `calendar`.

  ### Arguments

  * `year` is any integer year number.

  * `calendar` is any module that implements the `Calendar` and
    `Calendrical` behaviours or `Calendar.ISO`.

  ### Returns

  * A `t:Date.t/0` in the `Calendrical.Gregorian` calendar or

  * `{:error, %Calendrical.InvalidDateError{}}`.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.last_gregorian_day_of_year(2019, Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 31, month: 12, year: 2019}

      iex> Calendrical.last_gregorian_day_of_year(2019, Calendrical.NRF)
      %Date{calendar: Calendrical.Gregorian, day: 1, month: 2, year: 2020}

      iex> Calendrical.last_gregorian_day_of_year(5786, Calendrical.Hebrew)
      ~D[2026-09-11 Calendrical.Gregorian]

  """
  @spec last_gregorian_day_of_year(year(), calendar()) ::
          Date.t() | {:error, Exception.t()}
  def last_gregorian_day_of_year(year, calendar) do
    with {:ok, _calendar} <- validate_calendar(calendar),
         {:ok, _first, last} <- year_days(year, calendar) do
      date_at(last, Calendrical.Gregorian)
    end
  end

  @doc """
  Returns the `{year_of_era, era}` for
  a `date`.

  *This function differs slightly
  from `Date.year_of_era/1`. See the notes
  below*

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * a the year since the start of the era and
    the era of the year as a tuple.

  ### Notes

  1. Unlike `Date.year_of_era/1`, this function supports
    eras that change part way through the calendar
    year. This is common in the Japanese calendar where
    the eras change when a new emperor is ordained which
    can happen at any time of year. Therefore this
    function is consistent with `Date.year_of_era/1` for
    the Gregorian and related calendars, but returns a
    different (and more accurate) result for the Japanese
    calendar.

  2. This is also true for fiscal year calendars that
    start on a day other than January 1st. The year of
    era will depend on whether the calendar was configured
    with `year: :beginning`, `year: :ending` or `year: :majority`.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.year_of_era(~D[2019-01-01])
      {2019, 1}

      iex> Calendrical.year_of_era(Calendrical.first_day_of_year(2019, Calendrical.NRF))
      {2019, 1}

      iex> Calendrical.year_of_era(Calendrical.last_day_of_year(2019, Calendrical.NRF))
      {2019, 1}

  """
  @spec year_of_era(date()) :: {Calendar.day(), Calendar.era()} | Calendrical.date_error()

  def year_of_era(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :year_of_era) do
      calendar.year_of_era(year, month, day)
    end
  end

  @doc """
  Returns the `{day_of_era, era}` for
  a `date`.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * The day of the era, counted from its first day, and the era of the
    date's calendar year, as a tuple. A calendar whose year 1 begins on
    another day than 1 January AD 1 counts era 1 from the day it does:
    NRF's year 1 began 34 days into AD 1.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.day_of_era ~D[2019-01-01]
      {737060, 1}

      iex> Calendrical.day_of_era(Calendrical.first_day_of_year(2019, Calendrical.NRF))
      {737059, 1}

      iex> Calendrical.day_of_era(Calendrical.last_day_of_year(2019, Calendrical.NRF))
      {737422, 1}

  """
  @spec day_of_era(date()) :: {Calendar.day(), Calendar.era()} | Calendrical.date_error()

  def day_of_era(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :day_of_era) do
      calendar.day_of_era(year, month, day)
    end
  end

  @doc """
  Returns the ISO day of week for a `date`
  where `1` means `Monday` and `7` means
  `Sunday`.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * An integer ISO day of week in the range
    `1..7` where `1` is `Monday` and `7` is
    `Sunday`.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, for a map without a year, month
    and day, a `Calendrical.MissingFieldsError`, for a calendar that is
    not a calendar module, a `Calendrical.InvalidCalendarModuleError`, or
    for a date its calendar does not have, a `Calendrical.InvalidDateError`.

  ### Examples

      iex> {:ok, us_calendar} = Calendrical.calendar_from_locale("en")
      iex> {:ok, us_date} = Date.new(2025, 1, 1, us_calendar)
      iex> Calendrical.iso_day_of_week(us_date)
      3

  """
  @spec iso_day_of_week(date()) :: Calendar.day_of_week() | {:error, Exception.t()}

  def iso_day_of_week(date) when is_full_date(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :iso_day_of_week),
         :ok <- valid_date(calendar, year, month, day) do
      year
      |> calendar.date_to_iso_days(month, day)
      |> iso_days_to_day_of_week()
    end
  end

  def iso_day_of_week(date) do
    {:error, date_argument_error(:iso_day_of_week, 1, date)}
  end

  @doc """
  Returns the Modified Julian Day of
  a `t:Calendar.date/0`.

  ### Arguments

  * `date_or_datetime` is any `t:Calendar.date/0` or a `t:DateTime.t/0`.
    If a `t:DateTime.t/0` is given, the result will be given in
    the current timezone.

  ### Returns

  * a number representing the
    Modified Julian Day of the `date`, or

  * `{:error, %Calendrical.InvalidArgumentError{}}` for a value that is
    not a `t:Date.t/0` or a `t:DateTime.t/0`.

  ### Notes

  The Modified Julian Day is the number of days
  since November 17, 1858. Therefore this function
  only returns valid values for dates after this
  date.

  ### Examples

      iex> Calendrical.modified_julian_day(~D[2019-01-01])
      58484.0

      iex> Calendrical.modified_julian_day(~U[2019-01-01 12:00:00Z])
      58484.5

      iex> Calendrical.modified_julian_day(~U[2022-09-26 18:00:00.000Z])
      59848.75

      # If the given DateTime is not UTC, the result is given in
      # the local timezone. This example requires a time zone database
      # such as `tz` or `tzdata` to be configured.
      #
      #     dt = DateTime.shift_zone!(~U[2019-01-01 14:00:00Z], "America/Sao_Paulo")
      #     #=> #DateTime<2019-01-01 12:00:00-02:00 -02 America/Sao_Paulo>
      #     Calendrical.modified_julian_day(dt)
      #     #=> 58484.5

  """
  @spec modified_julian_day(Date.t() | DateTime.t()) :: float() | {:error, Exception.t()}
  def modified_julian_day(%DateTime{} = datetime) do
    date = DateTime.to_date(datetime)
    {seconds, _microseconds} = datetime |> DateTime.to_time() |> Time.to_seconds_after_midnight()

    mjd_from_date_and_seconds(date, seconds)
  end

  def modified_julian_day(%Date{} = date) do
    mjd_from_date_and_seconds(date, 0)
  end

  def modified_julian_day(date) do
    {:error, invalid_argument(:modified_julian_day, 1, :date, date)}
  end

  defp mjd_from_date_and_seconds(date, seconds) do
    mjd_integer_part = date_to_iso_days(date) - @mjd_epoch_in_iso_days
    mjd_offset = seconds * 1000 / :timer.hours(24)

    mjd_integer_part + mjd_offset
  end

  @doc """
  Returns the DateTime (defaulting to UTC timezone)
  for the given Modified Julian Day.

  ### Arguments

  * `mjd` is a number representing days passed since November 17, 1858 (Julian Calendar).

  ### Returns

  * a `t:DateTime.t/0` at UTC timezone, or

  * `{:error, exception}` for an `mjd` that is not a number, a
    `Calendrical.InvalidArgumentError`, or one whose date is outside the
    years -9999 to 9999 a `t:DateTime.t/0` takes, a
    `Calendrical.UnsupportedDateRangeError`.

  ### Examples

      iex> Calendrical.datetime_from_modified_julian_date(59848)
      ~U[2022-09-26 00:00:00.000Z]

      iex> Calendrical.datetime_from_modified_julian_date(59848.75)
      ~U[2022-09-26 18:00:00.000Z]

  """
  @spec datetime_from_modified_julian_date(number()) :: DateTime.t() | {:error, Exception.t()}
  def datetime_from_modified_julian_date(mjd) when is_number(mjd) do
    # fixed date conversion taken from Calixir library
    mjd_fixed = mjd + @mjd_epoch_in_mjd
    day_in_ms = :timer.hours(24)
    unix = day_in_ms * (mjd_fixed - @unix_epoch_fixed)

    case DateTime.from_unix(trunc(unix), :millisecond) do
      {:ok, datetime} ->
        datetime

      {:error, _out_of_range} ->
        {:error,
         Calendrical.UnsupportedDateRangeError.exception(
           calendar: Calendar.ISO,
           value: mjd,
           range: -9999..9999
         )}
    end
  end

  def datetime_from_modified_julian_date(mjd) do
    {:error, invalid_argument(:datetime_from_modified_julian_date, 1, :mjd, mjd)}
  end

  @doc """
  Returns the extended year of a `date`: one number for its year that runs on through every era of its calendar.

  It is the year TR35's `u` format symbol writes, and is the calendar's own year in every calendar but those that count back from an era: the Julian calendar has no year 0, so its 1 BC, year -1, has the extended year 0.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or more of the fields `:year`, `:month`, `:day` and optionally `:calendar`.

  ### Returns

  * The extended year as an integer.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.extended_year(~D[2019-01-01])
      2019

      iex> Calendrical.extended_year(Calendrical.last_day_of_year(2019, Calendrical.NRF))
      2019

      iex> Calendrical.extended_year(~D[-0001-06-15 Calendrical.Julian])
      0

  """
  @spec extended_year(date()) :: Calendar.year() | Calendrical.date_error()

  def extended_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :extended_year) do
      calendar.extended_year(year, month, day)
    end
  end

  @doc """
  Returns the related gregorian `year`
  number for a `date`.

  A related gregorian year is the gregorian
  year that is most closely associated with a
  date that is in another calendar.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * the related gregorian year as an
    integer.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.related_gregorian_year ~D[2019-01-01]
      2019

      iex> Calendrical.related_gregorian_year(Calendrical.first_day_of_year(2019, Calendrical.NRF))
      2019

      iex> Calendrical.related_gregorian_year(Calendrical.last_day_of_year(2019, Calendrical.NRF))
      2019

  """
  @spec related_gregorian_year(date()) :: Calendar.year() | Calendrical.date_error()

  def related_gregorian_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :related_gregorian_year) do
      calendar.related_gregorian_year(year, month, day)
    end
  end

  @doc """
  Returns the cycle `year`
  number for a `date`.

  A related gregorian year is the gregorian
  year that is most closely associated with a
  date that is in another calendar.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * the cyclic year as an integer.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.cyclic_year(~D[2019-01-01])
      2019

      iex> Calendrical.cyclic_year(Calendrical.first_day_of_year(2019, Calendrical.NRF))
      2019

      iex> Calendrical.cyclic_year(Calendrical.last_day_of_year(2019, Calendrical.NRF))
      2019

  """
  @spec cyclic_year(date()) :: Calendar.year() | Calendrical.date_error()

  def cyclic_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :cyclic_year) do
      calendar.cyclic_year(year, month, day)
    end
  end

  @doc """
  Returns the `quarter` number for
  a `date`.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * The quarter of the year as an integer.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.quarter_of_year(~D[2019-01-01])
      1

      iex> Calendrical.quarter_of_year(Calendrical.first_day_of_year(2019, Calendrical.NRF))
      1

      iex> Calendrical.quarter_of_year(Calendrical.last_day_of_year(2019, Calendrical.NRF))
      4

  """
  @spec quarter_of_year(date()) ::
          Calendrical.quarter() | Calendrical.date_error()

  def quarter_of_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :quarter_of_year) do
      calendar.quarter_of_year(year, month, day)
    end
  end

  @doc """
  Returns the `month` number for
  a `date`.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * The month of the year as an integer: the CLDR month the date's
    month is named by, which for a calendar of weeks is the Gregorian
    month its year begins in, counted on.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.month_of_year(~D[2019-01-01])
      1
      iex> Calendrical.month_of_year(~D[2019-12-01])
      12

  The NRF year begins in February, so its twelfth month is named by
  January and its sixth, which holds week 26, by July:

      iex> Calendrical.month_of_year(~D[2019-W52-1 Calendrical.NRF])
      1
      iex> Calendrical.month_of_year(~D[2019-W26-1 Calendrical.NRF])
      7

  """
  @spec month_of_year(date()) ::
          Calendar.month()
          | {Calendar.month(), leap_month :: :leap}
          | Calendrical.date_error()

  def month_of_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :month_of_year) do
      calendar.month_of_year(year, month, day)
    end
  end

  @doc """
  Returns a year's months in order, named traditionally, with any
  leap month among them.

  For a lunisolar calendar the list is the year's traditional months
  in the order the year holds them, with the leap month as
  `{month, :leap}` after the month it follows. For every other
  calendar the months are their own numbering, so the list is simply
  `1` up to the year's month count. The nth element of the list names
  the year's nth ordinal month — the month a date of the calendar
  carries.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or more of
    the fields `:year`, `:month`, `:day` and optionally `:calendar`.

  ### Returns

  * A list of `t:traditional_month/0` in time order, or

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a map
    whose `:calendar` is not a calendar module.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.traditional_months(Date.new!(4660, 1, 1, Calendrical.Chinese))
      [1, 2, {2, :leap}, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]

      iex> Calendrical.traditional_months(~D[2026-01-01])
      [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]

  """
  @spec traditional_months(date()) :: [traditional_month()] | {:error, Exception.t()}
  def traditional_months(date) do
    with {:ok, {year, _month, _day, calendar}} <- extract_date(date, :traditional_months) do
      traditional_months(year, calendar)
    end
  end

  @doc """
  Returns a year's months in order, named traditionally, with any
  leap month among them.

  This is `traditional_months/1` with the year and calendar supplied
  directly; use this arity when the calendar is chosen at runtime.

  ### Arguments

  * `year` is any year in `calendar`.

  * `calendar` is a module implementing the `Calendrical` behaviour.

  ### Returns

  * A list of `t:traditional_month/0` in time order.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      # The Hebrew year 5784 is a leap year: Adar I follows the
      # fifth traditional month
      iex> Calendrical.traditional_months(5784, Calendrical.Hebrew)
      [1, 2, 3, 4, 5, {5, :leap}, 6, 7, 8, 9, 10, 11, 12]

      iex> Calendrical.traditional_months(5785, Calendrical.Hebrew)
      [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]

      iex> Calendrical.traditional_months(2026, Calendrical.Gregorian)
      [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]

  """
  @spec traditional_months(Calendar.year(), calendar()) ::
          [traditional_month()] | {:error, Exception.t()}
  def traditional_months(year, Calendar.ISO) do
    traditional_months(year, Calendrical.Gregorian)
  end

  def traditional_months(year, calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      calendar.traditional_months(year)
    end
  end

  @doc """
  Returns the days of a named month in a year, in the order of time.

  A calendar that counts its months from the year's first day can
  split the month that names them: `Calendrical.Julian.March25` begins
  its year on 25 March, so its March is two counted months, the year's
  month 1 (25-31 March) and its month 13 (1-24 March), 364 days apart.
  The named month's days are returned as one `t:Date.Range.t/0` per
  counted month that carries the name, earliest first.

  ### Arguments

  * `year` is any year in `calendar`.

  * `named_month` is the month that names the days: the month
    `cardinal_month/1` answers, which is the month field itself in a
    calendar whose months are their own numbering.

  * `calendar` is a module implementing the `Calendrical` behaviour.
    The default is `Calendrical.Gregorian`.

  ### Returns

  * A list of one or two `t:Date.Range.t/0` in time order, or `[]`
    when no month of the year carries the name.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.named_month(2026, 5)
      [Date.range(~D[2026-05-01 Calendrical.Gregorian], ~D[2026-05-31 Calendrical.Gregorian])]

      iex> Calendrical.named_month(1750, 3, Calendrical.Julian.March25)
      [
        Date.range(~D[1750-01-01 Calendrical.Julian.March25], ~D[1750-01-07 Calendrical.Julian.March25]),
        Date.range(~D[1750-13-01 Calendrical.Julian.March25], ~D[1750-13-24 Calendrical.Julian.March25])
      ]

      iex> Calendrical.named_month(2026, 14)
      []

  """
  @spec named_month(Calendar.year(), Calendar.month(), calendar()) ::
          [Date.Range.t()] | {:error, Exception.t()}
  def named_month(year, named_month, calendar \\ Calendrical.Gregorian)

  def named_month(year, named_month, Calendar.ISO) do
    named_month(year, named_month, Calendrical.Gregorian)
  end

  def named_month(year, named_month, calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      calendar.named_month(year, named_month)
    end
  end

  @doc """
  Returns the `{year, week_number}`
  for a `date`.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * a the week of the year as an
    integer or

  * `{:error, exception}` for a date the calendar does not have.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.week_of_year(~D[2019-01-01])
      {2019, 1}
      iex> Calendrical.week_of_year(~D[2019-12-01])
      {2019, 48}
      iex> Calendrical.week_of_year(~D[2019-W52-1 Calendrical.NRF])
      {2019, 52}
      iex> Calendrical.week_of_year(~D[2019-W26-1 Calendrical.NRF])
      {2019, 26}
      iex> Calendrical.week_of_year(~D[2019-12-01 Calendrical.Julian])
      {2019, 48}

  """
  @spec week_of_year(date()) :: {Calendar.year(), week()} | Calendrical.date_error()

  def week_of_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :week_of_year) do
      calendar.week_of_year(year, month, day)
    end
  end

  @doc """
  Returns the `ISO week` number for
  a `date`.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * a the ISO week of the year as an
    integer or

  * `{:error, exception}` for a date the calendar does not have.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.iso_week_of_year(~D[2019-01-01])
      {2019, 1}
      iex> Calendrical.iso_week_of_year(~D[2019-02-01])
      {2019, 5}
      iex> Calendrical.iso_week_of_year(~D[2019-W52-1 Calendrical.NRF])
      {2020, 4}
      iex> Calendrical.iso_week_of_year(~D[2019-W26-1 Calendrical.NRF])
      {2019, 30}
      iex> Calendrical.iso_week_of_year(~D[2019-12-01 Calendrical.Julian])
      {2019, 50}

  """
  @spec iso_week_of_year(date()) :: {Calendar.year(), week()} | Calendrical.date_error()

  def iso_week_of_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :iso_week_of_year) do
      calendar.iso_week_of_year(year, month, day)
    end
  end

  @doc """
  Returns the `{month, week_number}` for a `date`: the month the date's week belongs to and the week's number in it.

  The weeks are the calendar's own, so a day near the end of a month can be in the next month's first week. `Calendar.ISO` dates are counted in `Calendrical.Gregorian`, whose weeks begin on Monday and whose week 1 of a month is the week holding the month's first day, so Monday 31 December 2018 is in week 1 of January 2019. `Calendrical.ISO` keeps ISO 8601's rule, under which a week belongs to the month holding four or more of its days.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or more of the fields `:year`, `:month`, `:day` and optionally `:calendar`.

  ### Returns

  * a tuple of the form `{month, week}`, or

  * `{:error, exception}` if the date is missing a field.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.week_of_month(~D[2019-01-01])
      {1, 1}
      iex> Calendrical.week_of_month(~D[2018-12-31])
      {1, 1}
      iex> Calendrical.week_of_month(~D[2021-10-01 Calendrical.ISO])
      {9, 5}
      iex> {:ok, weeks_from_first_day} = Calendrical.new(MyApp.WeeksFromFirstDay, :month, weeks: :from_first_day)
      iex> Calendrical.week_of_month(Date.convert!(~D[2019-01-01], weeks_from_first_day))
      {1, 1}
      iex> Calendrical.week_of_month(Date.convert!(~D[2018-12-31], weeks_from_first_day))
      {12, 5}
      iex> Calendrical.week_of_month(~D[2018-12-31 Calendrical.Julian])
      {12, 5}

  """
  @spec week_of_month(date()) :: {Calendar.month(), week()} | Calendrical.date_error()

  def week_of_month(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :week_of_month) do
      calendar.week_of_month(year, month, day)
    end
  end

  @doc """
  Returns the `day` of the year
  for a `date`.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or a map with one or
    more of the fields `:year`, `:month`, `:day` and
    optionally `:calendar`.

  ### Returns

  * The day of the year as an integer, counting the year's first day as 1.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Calendrical.day_of_year(~D[2019-01-01])
      1

      iex> Calendrical.day_of_year(~D[2016-12-31])
      366

      iex> Calendrical.day_of_year(~D[2019-12-31])
      365

      iex> Calendrical.day_of_year(~D[2019-W52-7 Calendrical.NRF])
      364

      iex> Calendrical.day_of_year(~D[2012-W53-7 Calendrical.NRF])
      371

  """
  @spec day_of_year(date()) :: Calendar.day() | Calendrical.date_error()

  def day_of_year(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :day_of_year) do
      calendar.day_of_year(year, month, day)
    end
  end

  @doc """
  Returns the number of weeks in a year.

  ### Arguments

  * `date` is any `t:Calendar.date/0` or an integer year
    or a map with one or more of the fields `:year`,
    `:month`, `:day` and optionally `:calendar`.

  ### Returns

  * The number of weeks in the year, as `Calendrical.Week.weeks_in_year/2`
    counts them: whole weeks, week 1 holding at least the fewest days of
    the year the calendar's `info/0` states, or

  * `{:error, exception}` for a year the calendar does not have.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, or whose calendar is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      # A Calendar.ISO date is handled by the default
      # Calendrical.Gregorian calendar: Monday-start weeks
      # with a one-day minimum first week (not ISO 8601 week
      # numbering — use Calendrical.ISO for that). The number
      # of weeks in a year is either 52 or 53 with each week
      # being 7 days. The first week may start in the Gregorian
      # year prior and end in the following Gregorian year.

      iex> Calendrical.weeks_in_year(~D[2022-01-01])
      52

      iex> Calendrical.weeks_in_year(~D[2023-01-01])
      53

      # For week calculations, the Calendrical.ISO and Calendrical.ISOWeek
      # have the same definition.

      iex> Calendrical.weeks_in_year(2023, Calendrical.ISO)
      52

      iex> Calendrical.weeks_in_year(2020, Calendrical.ISOWeek)
      53

      iex> Calendrical.weeks_in_year(~D[2026-W01-1 Calendrical.ISOWeek])
      53

      # A calendar whose weeks start on the first day of the year
      # has a short last week, its 53rd.

      iex> {:ok, weeks_from_first_day} = Calendrical.new(MyApp.WeeksFromFirstDay, :month, weeks: :from_first_day)
      iex> weeks_from_first_day.weeks_in_year(2023)
      53
      iex> weeks_from_first_day.weeks_in_year(2020)
      53

  """
  @spec weeks_in_year(date()) :: pos_integer() | {:error, Exception.t()}
  def weeks_in_year(date) do
    with {:ok, {year, _month, _day, calendar}} <- extract_date(date, :weeks_in_year) do
      calendar.weeks_in_year(year)
    end
  end

  @doc """
  Returns the dates in `calendar`, of the given `month` and `day`, that fall
  within the given Gregorian year.

  This dispatches the calendar's own `dates_in_gregorian_year/3`, so a
  calendar that overrides the default implementation answers here too; use
  this arity when the calendar is chosen at runtime.

  ### Arguments

  * `calendar` is a module implementing the `Calendrical` behaviour.

  * `gregorian_year` is the Gregorian year to search within.

  * `month` and `day` are a month and day in `calendar`.

  ### Returns

  * A list of zero, one or two `t:Date.t/0` values in `calendar`, earliest
    first. A calendar date recurs once per that calendar's own year, but the
    calendar and Gregorian years drift, so a Gregorian year can hold zero,
    one or two occurrences of it.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for a
    `gregorian_year`, `month` or `day` that is not an integer.

  ### Examples

      iex> Calendrical.dates_in_gregorian_year(Calendrical.Islamic.Civil, 2025, 1, 1)
      [~D[1447-01-01 Calendrical.Islamic.Civil]]

      # Ramadan 29 falls twice in the Gregorian year 2000
      iex> Calendrical.dates_in_gregorian_year(Calendrical.Islamic.Civil, 2000, 9, 29)
      [~D[1420-09-29 Calendrical.Islamic.Civil], ~D[1421-09-29 Calendrical.Islamic.Civil]]

  """
  @spec dates_in_gregorian_year(module(), Calendar.year(), Calendar.month(), Calendar.day()) ::
          [Date.t()] | {:error, Exception.t()}
  def dates_in_gregorian_year(calendar, gregorian_year, month, day)

  # `Calendar.ISO` has no `dates_in_gregorian_year/3` callback: its dates
  # are found as every calendar's are, and are its own.
  def dates_in_gregorian_year(Calendar.ISO, gregorian_year, month, day) do
    generic_dates_in_gregorian_year(Calendar.ISO, gregorian_year, month, day)
  end

  def dates_in_gregorian_year(calendar, gregorian_year, month, day) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      calendar.dates_in_gregorian_year(gregorian_year, month, day)
    end
  end

  @doc false
  # The default reckoning behind the `dates_in_gregorian_year/3` callback,
  # which every implementation delegates to unless it overrides the
  # callback: never dispatched back through the calendar, so an override
  # can call it too.
  def generic_dates_in_gregorian_year(calendar, gregorian_year, month, day)
      when is_integer(gregorian_year) and is_integer(month) and is_integer(day) do
    g_start = Calendrical.Gregorian.date_to_iso_days(gregorian_year, 1, 1)
    g_end = Calendrical.Gregorian.date_to_iso_days(gregorian_year + 1, 1, 1) - 1
    {start_year, _month, _day} = calendar.date_from_iso_days(g_start)

    for candidate_year <- [start_year, start_year + 1],
        {:ok, date} <- [Date.new(candidate_year, month, day, calendar)],
        iso_days = calendar.date_to_iso_days(candidate_year, month, day),
        iso_days >= g_start and iso_days <= g_end do
      date
    end
  end

  def generic_dates_in_gregorian_year(calendar, gregorian_year, month, day) do
    {argument, value} =
      cond do
        not is_integer(gregorian_year) -> {:gregorian_year, gregorian_year}
        not is_integer(month) -> {:month, month}
        true -> {:day, day}
      end

    {:error,
     Calendrical.InvalidArgumentError.exception(
       function: {calendar, :dates_in_gregorian_year, 3},
       argument: argument,
       value: value
     )}
  end

  @doc """
  Returns the number of weeks in a `year` for
  a `calendar`.

  ### Arguments

  * `year` is any integer year number.

  * `calendar` is any module that implements the `Calendar` and
    `Calendrical` behaviours or `Calendar.ISO`. `Calendar.ISO` is
    treated as the default `Calendrical.Gregorian` calendar —
    Monday-start weeks with a one-day minimum first week — the
    same convention applied to `Calendar.ISO` dates throughout
    Calendrical, not ISO 8601 week numbering. For ISO 8601 weeks
    (four-day minimum first week) use `Calendrical.ISO` or
    `Calendrical.ISOWeek`.

  ### Returns

  * The number of weeks in the year, or

  * `{:error, %Calendrical.InvalidDateError{}}` for a year the calendar does not have, or

  * `{:error, %Calendrical.MissingFieldsError{}}` when `year` is `nil`.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.weeks_in_year(2023, Calendar.ISO)
      53

      # ISO 8601 week numbering gives 52 weeks for 2023.

      iex> Calendrical.weeks_in_year(2023, Calendrical.ISO)
      52

      iex> Calendrical.weeks_in_year(2020, Calendrical.ISOWeek)
      53

  """
  @spec weeks_in_year(year(), calendar) :: pos_integer() | date_error()
  def weeks_in_year(year, Calendar.ISO) do
    Calendrical.Gregorian.weeks_in_year(year)
  end

  def weeks_in_year(year, calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      calendar.weeks_in_year(year)
    end
  end

  @doc """
  Returns whether a given date is a weekend day.

  Weekend days are locale-specific and depend on
  the policies of a given territory (country).

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * `:locale` is any locale or locale name validated
    by `Localize.validate_locale/1`.  The default is
    `Localize.get_locale/0` which returns the locale
    set for the current process.

  * `:territory` is any valid ISO-3166-2 territory
    that is validated by `Localize.validate_territory/1`.

  ### Notes

  When identifying which territory context within which
  to determine whether a given day is a weekend or not
  the following order applies:

  * A territory specified by the `:territory` option.

  * The territory defined as part of the `:locale` option.

  * The territory defined as part of the current processes
    default locale.

  ### Returns

  * `true` if the date is a weekend day in the territory, otherwise
    `false`.

  * `{:error, exception}` if the locale or territory is not known, for
    a `date` that is not one, as `iso_day_of_week/1` returns, or for
    `options` that are not a keyword list, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      # The default locale is `en-001` for which
      # the territory is `001` (the world). The weekend
      # for `001` is Saturday and Sunday
      iex> Calendrical.weekend? ~D[2019-03-23]
      true

      iex> Calendrical.weekend?(~D[2019-03-23], locale: :en)
      true

      iex> Calendrical.weekend?(~D[2019-03-23], territory: "IS")
      true

      # In India the official weekend is only Sunday
      iex> Calendrical.weekend?(~D[2019-03-23], locale: "en-IN")
      false

      # In Israel the weekend starts on Friday
      iex> Calendrical.weekend?(~D[2019-03-22], locale: :he)
      true

      iex> {:ok, israel} = Calendrical.calendar_for_territory(:IL)
      iex> Calendrical.weekend?(Date.convert!(~D[2019-03-22], israel), locale: :he)
      true

      # As it also does in Saudia Arabia
      iex> Calendrical.weekend?(~D[2019-03-22], locale: :"ar-SA")
      true

      # Sunday is not a weekend day in Saudi Arabia
      iex> Calendrical.weekend?(~D[2019-03-24], locale: :"ar-SA")
      false

  """
  @spec weekend?(date(), Keyword.t()) :: boolean | {:error, Exception.t()}

  def weekend?(date, options \\ [])

  def weekend?(date, options) when is_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, locale} <- Localize.validate_locale(locale),
         {:ok, default_territory} <- Localize.Territory.territory_from_locale(locale),
         territory = Keyword.get(options, :territory, default_territory),
         {:ok, weekend} <- weekend(territory),
         day_of_week when is_integer(day_of_week) <- iso_day_of_week(date) do
      day_of_week in weekend
    end
  end

  def weekend?(_date, options) do
    {:error, invalid_argument(:weekend?, 2, :options, options)}
  end

  @doc """
  Returns whether a given date is a weekday.

  Weekdays are locale-specific and depend on
  the policies of a given territory (region, country).

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * `:locale` is any locale or locale name validated
    by `Localize.validate_locale/1`.  The default is
    `Localize.get_locale/0` which returns the locale
    set for the current process.

  * `:territory` is any valid ISO-3166-2 territory
    that is validated by `Localize.validate_territory/1`.

  ### Notes

  When identifying which territory context within which
  to determine whether a given day is a weekday or not
  the following order applies:

  * A territory specified by the `:territory` option.

  * The territory defined as part of the `:locale` option.

  * The territory defined as part of the current processes
    default locale.

  ### Returns

  * `true` if the date is a weekday day in the territory, otherwise
    `false`.

  * `{:error, exception}` if the locale or territory is not known, for
    a `date` that is not one, as `iso_day_of_week/1` returns, or for
    `options` that are not a keyword list, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      # The default locale is `en-001` for which
      # the territory is `001` (the world). The weekdays
      # for `001` are Monday to Friday
      iex> Calendrical.weekday?(~D[2019-03-23], locale: :en)
      false

      iex> Calendrical.weekday?(~D[2019-03-23], territory: "IS")
      false

      # Saturday is a weekday in India
      iex> Calendrical.weekday?(~D[2019-03-23], locale: :"en-IN")
      true

      # Friday is not a weekday in Saudi Arabia
      iex> Calendrical.weekday?(~D[2019-03-22], locale: :"ar-SA")
      false

      # Friday is not a weekday in Israel
      iex> Calendrical.weekday?(~D[2019-03-22], locale: :he)
      false

      iex> {:ok, israel} = Calendrical.calendar_for_territory(:IL)
      iex> Calendrical.weekday?(Date.convert!(~D[2019-03-22], israel), locale: :he)
      false

  """
  @spec weekday?(date(), Keyword.t()) :: boolean | {:error, Exception.t()}

  def weekday?(date, options \\ [])

  def weekday?(date, options) when is_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, locale} <- Localize.validate_locale(locale),
         {:ok, default_territory} <- Localize.Territory.territory_from_locale(locale),
         territory = Keyword.get(options, :territory, default_territory),
         {:ok, weekdays} <- weekdays(territory),
         day_of_week when is_integer(day_of_week) <- iso_day_of_week(date) do
      day_of_week in weekdays
    end
  end

  def weekday?(_date, options) do
    {:error, invalid_argument(:weekday?, 2, :options, options)}
  end

  @doc """
  Returns the first day of a week for a given
  locale where `1` means `Monday` and `7` means `Sunday`.

  Note that the first day of the first week is commonly
  not aligned with the first day of the year.

  The day is found by `Localize.Calendar.first_day_for_locale/1`,
  which follows TR35: a `-u-fw-` day, else the first day of a
  `-u-rg-` region, else Monday for the `-u-ca-iso8601` calendar,
  else the first day of the locale's territory.

  ### Arguments

  * `locale` is any locale or locale name validated
    by `Localize.validate_locale/1`.

  ### Returns

  * `{:ok, day}` where `day` is the first day of the week,
    `1` meaning `Monday` and `7` meaning `Sunday`, or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.first_day_for_locale(:en)
      {:ok, 7}

      iex> Calendrical.first_day_for_locale("en-GB")
      {:ok, 1}

      iex> Calendrical.first_day_for_locale("en-u-fw-mon")
      {:ok, 1}

  """
  @spec first_day_for_locale(Localize.locale()) ::
          {:ok, day_of_week()} | {:error, Exception.t()}
  def first_day_for_locale(locale) do
    Localize.Calendar.first_day_for_locale(locale)
  end

  @doc """
  Returns the minimum days in the first week of a year
  for a given locale.

  The number is found by `Localize.Calendar.min_days_for_locale/1`,
  which honours a `-u-rg-` region as TR35 describes.

  ### Arguments

  * `locale` is any locale or locale name validated
    by `Localize.validate_locale/1`.

  ### Returns

  * `{:ok, days}` where `days` is the minimum number of days in
    the first week of the year, or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.min_days_for_locale(:en)
      {:ok, 1}

      iex> Calendrical.min_days_for_locale("en-GB")
      {:ok, 4}

  """
  @spec min_days_for_locale(Localize.locale()) ::
          {:ok, 1..7} | {:error, Exception.t()}
  def min_days_for_locale(locale) do
    Localize.Calendar.min_days_for_locale(locale)
  end

  @doc """
  Returns the days of the week that are a weekend
  in a territory (region, country).

  ### Arguments

  * `territory` is any territory code validated by
    `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, days}` where `days` is the list of weekend days,
    `1` meaning `Monday` and `7` meaning `Sunday`, or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.weekend("US")
      {:ok, [6, 7]}

      iex> Calendrical.weekend("IN")
      {:ok, [7]}

      iex> Calendrical.weekend("SA")
      {:ok, [5, 6]}

      iex> {:error, %Localize.UnknownTerritoryError{}} = Calendrical.weekend("yy")

  """
  @spec weekend(atom() | String.t()) :: {:ok, [day_of_week(), ...]} | {:error, Exception.t()}
  def weekend(territory) do
    Localize.Calendar.weekend(territory)
  end

  @doc """
  Returns the days of the week that are weekdays
  in a territory (region, country).

  ### Arguments

  * `territory` is any territory code validated by
    `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, days}` where `days` is the list of weekdays,
    `1` meaning `Monday` and `7` meaning `Sunday`, or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Notes

  The list of days may not be monotonic. See
  the example for Saudi Arabia below.

  ### Examples

      iex> Calendrical.weekdays("US")
      {:ok, [1, 2, 3, 4, 5]}

      iex> Calendrical.weekdays("IN")
      {:ok, [1, 2, 3, 4, 5, 6]}

      iex> Calendrical.weekdays("SA")
      {:ok, [1, 2, 3, 4, 7]}

      iex> {:error, %Localize.UnknownTerritoryError{}} = Calendrical.weekdays("yy")

  """
  @spec weekdays(atom() | String.t()) :: {:ok, [day_of_week(), ...]} | {:error, Exception.t()}
  def weekdays(territory) do
    Localize.Calendar.weekdays(territory)
  end

  @doc """
  Returns the first day of the week for a
  given territory.

  ### Arguments

  * `territory` is any territory code validated by
    `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, day}` where `day` is the first day of the week,
    `1` meaning `Monday` and `7` meaning `Sunday`, or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.first_day_for_territory(:US)
      {:ok, 7}

      iex> Calendrical.first_day_for_territory("GB")
      {:ok, 1}

  """
  @spec first_day_for_territory(atom() | String.t()) ::
          {:ok, day_of_week()} | {:error, Exception.t()}
  def first_day_for_territory(territory) do
    Localize.Calendar.first_day_for_territory(territory)
  end

  @doc """
  Returns the minimum days in the first week of
  a year for a given territory.

  ### Arguments

  * `territory` is any territory code validated by
    `Localize.validate_territory/1`.

  ### Returns

  * `{:ok, days}` where `days` is the minimum number of days in
    the first week of the year, or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.min_days_for_territory(:US)
      {:ok, 1}

      iex> Calendrical.min_days_for_territory(:GB)
      {:ok, 4}

  """
  @spec min_days_for_territory(atom() | String.t()) ::
          {:ok, 1..7} | {:error, Exception.t()}
  def min_days_for_territory(territory) do
    Localize.Calendar.min_days_for_territory(territory)
  end

  @doc """
  Returns the number of whole days in `n` weeks.

  A fractional number of weeks is truncated toward zero to whole
  days: one and a half weeks is 10 days.

  ### Arguments

  * `n` is a number of weeks, an integer or a float.

  ### Returns

  * The number of whole days in `n` weeks, as an integer, or

  * `{:error, %Calendrical.InvalidArgumentError{}}` for an `n` that is
    not a number.

  ### Examples

      iex> Calendrical.weeks_to_days(2)
      14

      iex> Calendrical.weeks_to_days(1.5)
      10

  """
  @spec weeks_to_days(number()) :: integer() | {:error, Exception.t()}
  def weeks_to_days(n) when is_number(n) do
    trunc(n * @days_in_a_week)
  end

  def weeks_to_days(n) do
    {:error, invalid_argument(:weeks_to_days, 1, :n, n)}
  end

  @doc """
  Formats a date into a string representation.

  Note that the output is not decorated with
  the calendar module name.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * The date as a string, in the calendar's own format.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, for a map without a year, month
    and day, a `Calendrical.MissingFieldsError`, for a calendar that is
    not a calendar module, a `Calendrical.InvalidCalendarModuleError`, or
    for a date its calendar does not have, a `Calendrical.InvalidDateError`.

  ### Examples

      iex> Calendrical.date_to_string(~D[2019-12-04])
      "2019-12-04"

      iex> Calendrical.date_to_string(~D[2019-06-04 Calendrical.NRF])
      "2019-06-04"

  """
  @spec date_to_string(Date.t()) :: String.t() | {:error, Exception.t()}
  def date_to_string(date) when is_full_date(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :date_to_string),
         :ok <- valid_date(calendar, year, month, day) do
      calendar.date_to_string(year, month, day)
    end
  end

  def date_to_string(date) do
    {:error, date_argument_error(:date_to_string, 1, date)}
  end

  @doc """
  An `inspect_fun/2` that can be configured in
  `Inspect.Opts` supporting inspection of user-defined
  calendars.

  This function can be configured in `IEx` for Elixir version 1.9
  and later by:

      IEx.configure(inspect: [inspect_fun: &Calendrical.inspect/2])
      :ok

  ### Arguments

  * `term` is any term.

  * `options` is a keyword list of options or an `t:Inspect.Opts.t/0`.

  ### Options

  * The options of `t:Inspect.Opts.t/0`.

  ### Returns

  * The `t:Inspect.Algebra.t/0` document for `term`, which renders a
    date or range of any calendar in its sigil form.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for `options` that
    are neither a keyword list nor an `t:Inspect.Opts.t/0`.

  ### Examples

      iex> ~D[2019-12-04 Calendrical.NRF]
      ...> |> Calendrical.inspect([])
      ...> |> Inspect.Algebra.format(80)
      ...> |> IO.iodata_to_binary()
      "~D[2019-12-04 Calendrical.NRF]"

  """
  @spec inspect(term, list() | Inspect.Opts.t()) :: String.t() | {:error, Exception.t()}
  # The Inspect protocol already renders dates and ranges in any
  # Calendrical calendar with the proper sigil form, so both clauses
  # delegate to it. The struct clause supports the documented
  # `IEx.configure/1` usage, where the second argument is an
  # `t:Inspect.Opts.t/0` rather than a keyword list.
  def inspect(term, options \\ [])

  def inspect(term, %Inspect.Opts{} = options) do
    term
    |> Inspect.Algebra.to_doc(options)
    |> Inspect.Algebra.format(options.width)
    |> IO.iodata_to_binary()
  end

  def inspect(term, options) when is_list(options) do
    if Keyword.keyword?(options) do
      Kernel.inspect(term, options)
    else
      {:error, invalid_argument(:inspect, 2, :options, options)}
    end
  end

  def inspect(_term, options) do
    {:error, invalid_argument(:inspect, 2, :options, options)}
  end

  @doc """
  Returns the current date or date range for
  a date period (year, quarter, month, week
  or day).

  ### Arguments

  * `date_or_date_range` is any `t:Calendar.date/0` or
    `t:Date.Range.t/0`.

  * `period` is `:year`, `:quarter`, `:month`,
    `:week` or `:day`.

  ### Returns

  * A `t:Calendar.date/0` when a `t:Calendar.date/0` is passed, or

  * A `t:Date.Range.t/0` when a `t:Date.Range.t/0` is passed, or

  * `{:error, exception}` for a `date_or_date_range` that is not a date
    or a range, a `Calendrical.InvalidArgumentError`, or a `period` that
    is not known, a `Calendrical.InvalidPartError`.

  ### Examples

      iex> Calendrical.current(~D[2019-01-01], :day)
      ~D[2019-01-01]

  """
  @spec current(date() | Date.Range.t(), :year | :quarter | :month | :week | :day) ::
          date() | Date.Range.t() | {:error, Exception.t()}
  def current(%Date.Range{first: date}, :year) do
    current(date, :year)
    |> Interval.year()
  end

  def current(date, :year) when is_map(date) do
    date
  end

  def current(%Date.Range{first: date}, :quarter) do
    current(date, :quarter)
    |> Interval.quarter()
  end

  def current(date, :quarter) when is_map(date) do
    date
  end

  def current(%Date.Range{first: date}, :month) do
    current(date, :month)
    |> Interval.month()
  end

  def current(date, :month) when is_map(date) do
    date
  end

  def current(%Date.Range{first: date}, :week) do
    current(date, :week)
    |> Interval.week()
  end

  def current(date, :week) when is_map(date) do
    date
  end

  def current(%Date.Range{first: date}, :day) do
    current(date, :day)
    |> Interval.day()
  end

  def current(date, :day) when is_map(date) do
    date
  end

  def current(date, period) when period in @date_periods do
    {:error, invalid_argument(:current, 2, :date, date)}
  end

  def current(_date, period) do
    {:error, Calendrical.InvalidPartError.exception(part: period, valid_parts: @date_periods)}
  end

  @doc """
  Returns the next date or date range for
  a date period (year, quarter, month, week
  or day).

  ### Arguments

  * `date_or_date_range` is any `t:Calendar.date/0` or
    `t:Date.Range.t/0`.

  * `period` is `:year`, `:quarter`, `:month`,
    `:week` or `:day`.

  * `options` is a keyword list of options.

  ### Options

  * No options are currently defined. The argument is reserved
    and ignored.

  ### Returns

  * A `t:Calendar.date/0` when a `t:Calendar.date/0` is passed, or

  * A `t:Date.Range.t/0` when a `t:Date.Range.t/0` is passed, or

  * `{:error, exception}` for a `period` that is not known, a
    `Calendrical.InvalidPartError`, for a map without a year, month and
    day, a `Calendrical.MissingFieldsError`, for a date its calendar does
    not have, a `Calendrical.InvalidDateError`, or for a value that is
    not a date or a range, a `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.next(~D[2019-01-01], :day)
      ~D[2019-01-02]

      iex> Calendrical.next(~D[2019-01-01], :month)
      ~D[2019-02-01]

      iex> Calendrical.next(~D[2019-01-01], :quarter)
      ~D[2019-04-01]

      iex> Calendrical.next(~D[2019-01-01], :year)
      ~D[2020-01-01]

  """
  @spec next(date() | Date.Range.t(), :year | :quarter | :month | :week | :day, Keyword.t()) ::
          Date.t() | Date.Range.t() | {:error, Exception.t()}
  def next(date_or_date_range, date_part, options \\ [])

  def next(%Date.Range{last: date}, :year, options) do
    next(date, :year, options)
    |> Interval.year()
  end

  def next(date, :year, _options) when is_full_date(date) do
    shifted(date, :next, year: 1)
  end

  def next(%Date.Range{first: date}, :quarter, options) do
    next(date, :quarter, options)
    |> Interval.quarter()
  end

  def next(date, :quarter, _options) when is_full_date(date) do
    shifted(date, :next, month: 3)
  end

  def next(%Date.Range{first: date}, :month, options) do
    next(date, :month, options)
    |> Interval.month()
  end

  def next(date, :month, _options) when is_full_date(date) do
    shifted(date, :next, month: 1)
  end

  # The week after a week is the one holding the day after it, so a week
  # cut short at the end of its calendar's year is never stepped over.
  def next(%Date.Range{last: date}, :week, options) do
    next(date, :day, options)
    |> Interval.week()
  end

  def next(date, :week, _options) when is_full_date(date) do
    shifted(date, :next, week: 1)
  end

  def next(%Date.Range{last: date}, :day, options) do
    next(date, :day, options)
    |> Interval.day()
  end

  def next(date, :day, _options) when is_full_date(date) do
    shifted(date, :next, day: 1)
  end

  def next(date, period, _options) do
    {:error, period_error(:next, date, period)}
  end

  @doc """
  Returns the previous date or date range for
  a date period (year, quarter, month, week
  or day).

  ### Arguments

  * `date_or_date_range` is any `t:Calendar.date/0` or
    `t:Date.Range.t/0`.

  * `period` is `:year`, `:quarter`, `:month`,
    `:week` or `:day`.

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * No options are currently defined. The argument is reserved
    and ignored.

  ### Returns

  * A `t:Calendar.date/0` when a `t:Calendar.date/0` is passed, or

  * A `t:Date.Range.t/0` when a `t:Date.Range.t/0` is passed, or

  * `{:error, exception}` for a `period` that is not known, a
    `Calendrical.InvalidPartError`, for a map without a year, month and
    day, a `Calendrical.MissingFieldsError`, for a date its calendar does
    not have, a `Calendrical.InvalidDateError`, or for a value that is
    not a date or a range, a `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.previous(~D[2019-01-01], :day)
      ~D[2018-12-31]

      iex> Calendrical.previous(~D[2019-01-01], :quarter)
      ~D[2018-10-01]

      iex> Calendrical.previous(~D[2019-01-01], :month)
      ~D[2018-12-01]

      iex> Calendrical.previous(~D[2019-01-01], :year)
      ~D[2018-01-01]

  """
  @spec previous(
          date() | Date.Range.t(),
          :year | :quarter | :month | :week | :day,
          Keyword.t()
        ) :: Date.t() | Date.Range.t() | {:error, Exception.t()}
  def previous(date_or_date_range, date_part, options \\ [])

  def previous(%Date.Range{first: date}, :year, options) do
    previous(date, :year, options)
    |> Interval.year()
  end

  def previous(date, :year, _options) when is_full_date(date) do
    shifted(date, :previous, year: -1)
  end

  def previous(%Date.Range{last: date}, :quarter, options) do
    previous(date, :quarter, options)
    |> Interval.quarter()
  end

  def previous(date, :quarter, _options) when is_full_date(date) do
    shifted(date, :previous, month: -3)
  end

  def previous(%Date.Range{last: date}, :month, options) do
    previous(date, :month, options)
    |> Interval.month()
  end

  def previous(date, :month, _options) when is_full_date(date) do
    shifted(date, :previous, month: -1)
  end

  # The week before a week is the one holding the day before it, so a week
  # cut short at the start of its calendar's year is never stepped over.
  def previous(%Date.Range{first: date}, :week, options) do
    previous(date, :day, options)
    |> Interval.week()
  end

  def previous(date, :week, _options) when is_full_date(date) do
    shifted(date, :previous, week: -1)
  end

  def previous(%Date.Range{first: date}, :day, options) do
    # Symmetric with next/3: range in, range out.
    date
    |> previous(:day, options)
    |> Interval.day()
  end

  def previous(date, :day, _options) when is_full_date(date) do
    shifted(date, :previous, day: -1)
  end

  def previous(date, period, _options) do
    {:error, period_error(:previous, date, period)}
  end

  # A date shifted by a duration, in the calendar it is given in.
  defp shifted(date, function, duration) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, function),
         %Date{} = date <- new_date(year, month, day, own_calendar(date, calendar)) do
      Date.shift(date, duration)
    end
  end

  # The calendar a date is given in: `Calendar.ISO` stays itself, though
  # `Calendrical.Gregorian` answers for it.
  defp own_calendar(%{calendar: Calendar.ISO}, _calendar) do
    Calendar.ISO
  end

  defp own_calendar(_date, calendar) do
    calendar
  end

  # The reason there is no next or previous period: a period that is not
  # known, or a date that is not one.
  defp period_error(_function, _date, period) when period not in @date_periods do
    Calendrical.InvalidPartError.exception(part: period, valid_parts: @date_periods)
  end

  defp period_error(function, date, _period) do
    date_argument_error(function, 3, date)
  end

  @doc """
  Localize a date by converting it to the calendar
  introspected from the current process locale.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * `{:ok, date}` where `date` is converted into the calendar
    associated with `Localize.get_locale/0`.

  * `{:error, exception}` if the locale has no calendar.

  * `{:error, exception}` for a map without a year, month and day, a
    `Calendrical.MissingFieldsError`, for a value that is not a date, a
    `Calendrical.InvalidArgumentError`, or for a calendar that is not a
    calendar module, a `Calendrical.InvalidCalendarModuleError`.

  ### Examples

      iex> Localize.with_locale(:fr, fn -> Calendrical.localize(~D[2022-06-09]) end)
      {:ok, %Date{year: 2022, month: 6, day: 9, calendar: Calendrical.FR}}

  """
  @spec localize(any_date_time()) ::
          {:ok, any_date_time()} | {:error, Exception.t()}

  @spec localize(any_date_time(), Keyword.t() | atom()) ::
          {:ok, any_date_time()} | {:error, Exception.t()}

  @spec localize(any_date_time(), atom(), Keyword.t()) ::
          String.t() | {:error, Exception.t()}

  def localize(date) do
    localize(date, [])
  end

  @doc """
  Localize a date by converting it to calendar
  introspected from the provided or default locale.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  * `options` is a `t:Keyword.t/0` list of options. When it is
    instead an atom naming a date part, this function returns
    `localize(date, part, [])`, see `localize/3`.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  ### Returns

  * `{:ok, date}` where `date` is converted into the calendar
    associated with the current or provided locale.

  * `{:error, exception}` if the locale is invalid or has no calendar,
    for a map without a year, month and day, a
    `Calendrical.MissingFieldsError`, or for a value that is not a date,
    a `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.localize(~D[2022-06-09], locale: "fr")
      {:ok, %Date{year: 2022, month: 6, day: 9, calendar: Calendrical.FR}}

  """
  def localize(date, options)
      when is_list(options) and is_full_date(date) and is_map_key(date, :calendar) do
    locale = Keyword.get(options, :locale, Localize.get_locale())

    with {:ok, locale} <- Localize.validate_locale(locale),
         {:ok, calendar} <- calendar_from_locale(locale),
         {:ok, _fields} <- extract_date(date, :localize) do
      convert_date(date, calendar)
    end
  end

  def localize(date, options) when is_list(options) do
    {:error, date_argument_error(:localize, 2, date)}
  end

  @doc """
  Returns a localized string for a part of
  a `t:Calendar.date/0`.

  ### Arguments

  * `date` is any `t:Calendar.date/0`. For the `:day_period` part it
    is a time or date-time, named by its hour; for the `:day_periods`
    part it is a day period key such as `:noon` or `:morning1`.

  * `part` is one of `:era`, `:cyclic_year`, `:quarter`, `:month`,
    `:day_of_week`, `:days_of_week`, `:day_period` or `:day_periods`.

  * `options` is a `t:Keyword.t/0` list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `:type` is `:format` or `:stand_alone`. The default is `:format`.

  * `:style` is one of `:wide`, `:abbreviated` or `:narrow`. The
    default is `:abbreviated`.

  * `:era` will, if set to `:variant` localize the era using
    the variant data. In the `:en` locale, this will produce `CE` and
    `BCE` rather than the default `AD` and `BC`.

  * `:day_period` will, if set to `:variant` localize the "AM"/"PM"
    time period indicator with the variant data. In the `:en` locale,
    this will produce `am` and `pm` rather than the default `AM` and `PM`.

  * `:calendar` is the calendar module whose day period names the
    `:day_periods` part reads. The default is `Calendrical.Gregorian`.
    Every other part is named from the date's own calendar.

  ### Returns

  * A string representing the localized date part, or

  * A list of `{day_of_week, name}` tuples when `part` is
    `:days_of_week`. The days are in week order for the given date's
    calendar, or

  * A map of the `:default` and `:variant` names when `part` is
    `:day_periods` and the day period is `:am` or `:pm`, or

  * `{:error, exception}` for a `part`, `:type` or `:style` that is not
    known, a `Calendrical.InvalidPartError`, `Calendrical.InvalidTypeError`
    or `Calendrical.InvalidStyleError`, for a date its calendar does
    not have, a `Calendrical.InvalidDateError`, for a `:day_period` of a
    value with no hour, a `Calendrical.MissingFieldsError`, for a day
    period the locale does not name, a `Calendrical.NotDefinedError`,
    for a `:calendar` option that is not a calendar module, a
    `Calendrical.InvalidCalendarModuleError`, for a `date` that is not a map
    or `options` that are not a keyword list, a
    `Calendrical.InvalidArgumentError`, or the error Localize returns
    where it cannot name the part.

  ### Examples

      iex> Calendrical.localize(~D[2019-01-01], :era)
      "AD"

      iex> Calendrical.localize(~D[2019-01-01], :era, era: :variant)
      "CE"

      iex> Calendrical.localize(~D[2019-01-01], :day_of_week)
      "Tue"

      iex> Calendrical.localize(~D[0001-01-01], :day_of_week)
      "Mon"

      iex> Calendrical.localize(~D[2019-01-01], :days_of_week)
      [{1, "Mon"}, {2, "Tue"}, {3, "Wed"}, {4, "Thu"}, {5, "Fri"}, {6, "Sat"}, {7, "Sun"}]

      iex> Calendrical.localize(~D[2019-06-01], :era)
      "AD"

      iex> Calendrical.localize(~D[2019-06-01], :quarter)
      "Q2"

      iex> Calendrical.localize(~D[2019-06-01], :month)
      "Jun"

      iex> Calendrical.localize(~D[2019-06-01], :day_of_week)
      "Sat"

      iex> Calendrical.localize(~D[2019-06-01], :day_of_week, style: :wide)
      "Saturday"

      iex> Calendrical.localize(~D[2019-06-01], :day_of_week, style: :narrow)
      "S"

      iex> Calendrical.localize(~D[2019-06-01], :day_of_week, locale: "ar")
      "السبت"

  """
  @spec localize(datetime :: any_date_time() | atom(), part :: part(), options :: Keyword.t()) ::
          String.t()
          | [{Calendar.day_of_week(), String.t()}]
          | %{optional(atom()) => String.t()}
          | {:error, Exception.t()}

  def localize(datetime, part, options \\ [])

  def localize(%{calendar: Calendar.ISO} = datetime, part, options) when is_list(options) do
    with {:ok, datetime} <- with_calendar(datetime, Calendrical.Gregorian) do
      localize(datetime, part, options)
    end
  end

  def localize(datetime, part, options) when is_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    type = Keyword.get(options, :type, :format)
    style = Keyword.get(options, :style, :abbreviated)

    with {:ok, locale} <- Localize.validate_locale(locale),
         {:ok, part} <- validate_part(part),
         {:ok, type} <- validate_type(type),
         {:ok, style} <- validate_style(style),
         :ok <- localizable(datetime, part) do
      localize(datetime, part, type, style, locale, options)
    end
  end

  def localize(_datetime, _part, options) do
    {:error, invalid_argument(:localize, 3, :options, options)}
  end

  @doc false
  def localize(datetime, part, type, style, locale, options \\ [])

  def localize(datetime, :era, _type, style, locale, options) do
    calendar = Map.get(datetime, :calendar, @default_calendar)
    variant? = options[:era] == :variant

    with {_day_of_era, era} when is_integer(era) <- day_of_era(datetime),
         {:ok, eras} <- Localize.Calendar.eras(locale, calendar) do
      era_key =
        if variant? do
          -era - 1
        else
          era
        end

      get_in(eras, [style, era_key])
    end
  end

  def localize(datetime, :cyclic_year, type, style, locale, _options) do
    names_calendar = names_calendar(datetime)

    case cyclic_year(datetime) do
      {:error, reason} ->
        {:error, reason}

      cyclic_year ->
        cyclic_year_name(cyclic_year, locale, names_calendar, type, style)
    end
  end

  @doc false
  def localize(datetime, :quarter, type, style, locale, _options) do
    names_calendar = names_calendar(datetime)

    case quarter_of_year(datetime) do
      {:error, reason} ->
        {:error, reason}

      quarter ->
        with {:ok, quarters} <- Localize.Calendar.quarters(locale, names_calendar) do
          get_in(quarters, [type, style, quarter])
        end
    end
  end

  @doc false
  def localize(datetime, :month, :numeric, _style, locale, _options) do
    names_calendar = names_calendar(datetime)

    case cldr_month(datetime) do
      month when is_number(month) ->
        month

      {month, :leap} when is_number(month) ->
        with {:ok, month_patterns} <- leap_month_patterns(locale, names_calendar) do
          numeric_leap_month(month_patterns, month)
        end

      error ->
        error
    end
  end

  def localize(datetime, :month, type, style, locale, _options) do
    calendar = Map.get(datetime, :calendar, @default_calendar)

    datetime =
      datetime
      |> Map.put_new(:year, Date.utc_today().year)
      |> Map.put_new(:calendar, calendar)

    names_calendar = names_calendar(datetime)

    case cldr_month(datetime) do
      month when is_number(month) ->
        with {:ok, months_data} <- Localize.Calendar.months(locale, names_calendar) do
          get_in(months_data, [type, style, month])
        end

      {month, :leap} when is_number(month) ->
        with {:ok, months_data} <- Localize.Calendar.months(locale, names_calendar) do
          leap_month_name(months_data, locale, names_calendar, type, style, month)
        end

      error ->
        error
    end
  end

  @doc false
  def localize(datetime, :day_of_week, type, style, locale, _options)
      when is_full_date(datetime) do
    with :ok <- date_check(datetime),
         {:ok, days_data} <- Localize.Calendar.days(locale, names_calendar(datetime)) do
      get_in(days_data, [type, style, iso_day_of_week(datetime)])
    end
  end

  def localize(date, :day_of_week, _type, _style, _locale, _options) do
    {:error,
     missing_date_error(
       "localize",
       Map.get(date, :year),
       Map.get(date, :month),
       Map.get(date, :day)
     )}
  end

  @doc false
  def localize(datetime, :days_of_week, type, style, locale, _options) do
    with :ok <- date_check(datetime) do
      days_of_week(datetime, type, style, locale)
    end
  end

  @doc false
  def localize(%{hour: hour} = time, :day_period, type, style, locale, options)
      when is_integer(hour) do
    am_pm = am_pm(hour)
    preference = options[:day_period]

    default_or_variant =
      if preference == :variant do
        :variant
      else
        :default
      end

    with {:ok, day_periods} <- Localize.Calendar.day_periods(locale, names_calendar(time)) do
      am_pm = get_in(day_periods, [type, style, am_pm])
      Map.get(am_pm, default_or_variant) || Map.get(am_pm, :default)
    end
  end

  def localize(time, :day_period, _type, _style, _locale, _options) do
    hour =
      if is_map(time) do
        Map.get(time, :hour)
      end

    {:error, Calendrical.MissingFieldsError.exception(function: "localize", fields: [hour: hour])}
  end

  @doc false
  def localize(day_period, :day_periods, type, style, locale, options) do
    calendar = Keyword.get(options, :calendar, @default_calendar)

    with {:ok, calendar} <- validate_calendar(calendar),
         {:ok, day_periods_data} <- Localize.Calendar.day_periods(locale, calendar) do
      day_period_name(get_in(day_periods_data, [type, style, day_period]), calendar, day_period)
    end
  end

  # A day period's name, or the map of its default and variant names for
  # `:am` and `:pm`; a key the locale does not name is no day period.
  defp day_period_name(name, _calendar, _day_period) when is_binary(name) or is_map(name) do
    name
  end

  defp day_period_name(_no_name, calendar, day_period) do
    {:error,
     Calendrical.NotDefinedError.exception(
       calendar: calendar,
       question: :day_periods,
       value: day_period
     )}
  end

  # A leap month written in numbers, by the calendar's numeric leap
  # pattern where it has one.
  defp numeric_leap_month(month_patterns, month) when is_map(month_patterns) do
    leap_pattern = get_in(month_patterns, [:numeric, :all, :leap])

    [to_string(month)]
    |> Localize.Substitution.substitute(leap_pattern)
    |> :erlang.iolist_to_binary()
  end

  defp numeric_leap_month(_no_patterns, month) do
    to_string(month)
  end

  # Calendars such as Hebrew encode the leap-year variant of a month
  # directly in the months data under a `_yeartype_leap` key; where no
  # variant exists, the `month_patterns` substitution of the lunisolar
  # calendars names the leap month from the month it follows.
  defp leap_month_name(months_data, locale, names_calendar, type, style, month) do
    case get_in(months_data, [type, style, :"#{month}_yeartype_leap"]) do
      variant when is_binary(variant) ->
        variant

      _no_variant ->
        substituted_leap_month(months_data, locale, names_calendar, type, style, month)
    end
  end

  defp substituted_leap_month(months_data, locale, names_calendar, type, style, month) do
    name = get_in(months_data, [type, style, month])

    with {:ok, month_patterns} <- leap_month_patterns(locale, names_calendar) do
      substitute_leap_month(month_patterns, name, type, style)
    end
  end

  # The patterns that name a calendar's leap months, or `nil` where the
  # locale's data has none for it (the Hebrew calendar names its leap month
  # in its month names); any other error is returned.
  defp leap_month_patterns(locale, names_calendar) do
    case Localize.Calendar.month_patterns(locale, names_calendar) do
      {:error, %Localize.ItemNotFoundError{}} -> {:ok, nil}
      other -> other
    end
  end

  defp substitute_leap_month(month_patterns, name, type, style) when is_map(month_patterns) do
    leap_pattern = get_in(month_patterns, [type, style, :leap])

    [to_string(name)]
    |> Localize.Substitution.substitute(leap_pattern)
    |> :erlang.iolist_to_binary()
  end

  defp substitute_leap_month(_no_patterns, name, _type, _style) do
    name
  end

  # CLDR cyclic names are keyed by the position in the sexagesimal cycle
  # (1..60), which the lunisolar calendars return; other calendars return
  # their year, so it is reduced before the lookup. A calendar whose
  # locale data has no cyclic names, or none at this type and style, is
  # written as its numeric year; any other error is returned.
  defp cyclic_year_name(cyclic_year, locale, names_calendar, type, style) do
    case Localize.Calendar.cyclic_years(locale, names_calendar) do
      {:ok, cyclic_year_data} ->
        cyclic_year_data
        |> get_in([:years, type, style, Localize.Utils.Math.amod(cyclic_year, 60)])
        |> cyclic_year_or_number(cyclic_year)

      {:error, %Localize.ItemNotFoundError{}} ->
        to_string(cyclic_year)

      {:error, _reason} = error ->
        error
    end
  end

  defp cyclic_year_or_number(name, _cyclic_year) when is_binary(name) do
    name
  end

  defp cyclic_year_or_number(_no_name, cyclic_year) do
    to_string(cyclic_year)
  end

  # The CLDR month of a date, from its year and month alone, so a partial
  # date with no day has one; a missing year or month is a missing field.
  defp cldr_month(%{year: year, month: month} = date)
       when is_integer(year) and is_integer(month) do
    calendar = Map.get(date, :calendar, @default_calendar)
    calendar.cldr_month(year, month)
  end

  defp cldr_month(date) do
    {:error,
     Calendrical.MissingFieldsError.exception(
       function: "month_of_year",
       fields: [year: Map.get(date, :year), month: Map.get(date, :month)]
     )}
  end

  # The calendar whose CLDR data names a date's months, days and periods:
  # the member of a composite calendar in effect on the date, and otherwise
  # the date's own calendar. Localize derives the CLDR calendar type from
  # the module it is given. A date without its month or day is taken on the
  # first; a value without a year, or a calendar that is no Calendrical
  # calendar, is its own calendar.
  defp names_calendar(%{year: year} = datetime) when is_integer(year) do
    calendar = Map.get(datetime, :calendar, @default_calendar)

    if calendar_module?(calendar) do
      Calendrical.Info.in_effect(
        calendar,
        year,
        integer_or_first(Map.get(datetime, :month)),
        integer_or_first(Map.get(datetime, :day))
      )
    else
      calendar
    end
  end

  defp names_calendar(datetime) do
    Map.get(datetime, :calendar, @default_calendar)
  end

  defp integer_or_first(value) when is_integer(value) do
    value
  end

  defp integer_or_first(_value) do
    1
  end

  # The seven days of the week that holds `date`, in its calendar's week
  # order. A calendar week cut short at the start or end of its year still
  # has seven days of the week, so they count from the date's own day of
  # the week whenever the calendar's week holds fewer.
  defp days_of_week(datetime, type, style, locale) do
    names =
      for date <- days_of_the_week(datetime) do
        day_of_week_name(date, type, style, locale)
      end

    error = Enum.find(names, &match?({:error, _reason}, &1))

    if is_nil(error) do
      names
    else
      error
    end
  end

  defp day_of_week_name(date, type, style, locale) do
    with {:ok, days_data} <- Localize.Calendar.days(locale, names_calendar(date)) do
      {day_of_week(date), get_in(days_data, [type, style, iso_day_of_week(date)])}
    end
  end

  # A date whose fields its calendar has, or the error naming it.
  defp valid_date(calendar, year, month, day) do
    if calendar.valid_date?(year, month, day) do
      :ok
    else
      {:error,
       Calendrical.InvalidDateError.exception(calendar: calendar, value: {year, month, day})}
    end
  end

  defp date_check(%{year: year, month: month, day: day} = date) do
    calendar = Map.get(date, :calendar, @default_calendar)

    if calendar.valid_date?(year, month, day) do
      :ok
    else
      {:error,
       Calendrical.InvalidDateError.exception(calendar: calendar, value: {year, month, day})}
    end
  end

  defp days_of_the_week(date) do
    case Interval.week(date) do
      %Date.Range{first_in_iso_days: first, last_in_iso_days: last} = week
      when last - first == 6 ->
        week

      _short_week ->
        first = Date.add(date, 1 - day_of_week(date))
        Date.range(first, Date.add(first, 6))
    end
  end

  defp am_pm(hour) when hour < 12 or rem(hour, 24) < 12 do
    :am
  end

  defp am_pm(_hour) do
    :pm
  end

  # Get the calendar-specific day of the week as the day
  # of the week in Calendar.ISO which starts with 1 == Monday.
  @doc false
  def cardinal_day_of_week(day, calendar) do
    if Code.ensure_loaded?(calendar) && function_exported?(calendar, :info, 0) do
      do_cardinal_day_of_week(day, calendar.info().weeks)
    else
      day
    end
  end

  @doc false
  def do_cardinal_day_of_week(day, %{first_day: first_day}) when is_integer(first_day) do
    Localize.Utils.Math.amod(day + first_day - 1, @days_in_a_week)
  end

  def do_cardinal_day_of_week(day, _weeks) do
    day
  end

  @doc """
  Returns the month names of a calendar, keyed by ordinal month.

  ### Arguments

  * `calendar` is a calendar module. A CLDR calendar type such as
    `:gregorian` is not a calendar and is an error.

  * `options` is a keyword list of options.

  ### Options

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `:type` is one of `:stand_alone` or `:format`. The default
    is `:format`.

  * `:style` is one of `:abbreviated`, `:wide` or `:narrow`.
    The default is `:abbreviated`.

  ### Returns

  * A map of month names keyed by ordinal month number, or

  * `{:error, exception}` for a calendar that is not a calendar module
    (`Calendrical.InvalidCalendarModuleError`), or a locale, type or style
    that is not known.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for `options` that
    are not a keyword list.

  ### Examples

      iex> Calendrical.month_names(Calendar.ISO, style: :wide)
      %{
        1 => "January",
        2 => "February",
        3 => "March",
        4 => "April",
        5 => "May",
        6 => "June",
        7 => "July",
        8 => "August",
        9 => "September",
        10 => "October",
        11 => "November",
        12 => "December"
      }

      iex> Calendrical.month_names(Calendar.ISO, locale: :de)
      %{
        1 => "Jan.",
        2 => "Feb.",
        3 => "März",
        4 => "Apr.",
        5 => "Mai",
        6 => "Juni",
        7 => "Juli",
        8 => "Aug.",
        9 => "Sept.",
        10 => "Okt.",
        11 => "Nov.",
        12 => "Dez."
      }

      iex> Calendrical.month_names(Calendrical.Gregorian, locale: :fr, style: :narrow)
      %{
        1 => "J",
        2 => "F",
        3 => "M",
        4 => "A",
        5 => "M",
        6 => "J",
        7 => "J",
        8 => "A",
        9 => "S",
        10 => "O",
        11 => "N",
        12 => "D"
      }

  """
  @spec month_names(calendar :: calendar(), options :: Keyword.t()) ::
          %{pos_integer() => String.t()} | {:error, Exception.t()}

  def month_names(calendar, options \\ [])

  def month_names(Calendar.ISO, options) do
    month_names(Calendrical.Gregorian, options)
  end

  def month_names(calendar, options) when is_list(options) do
    locale = Keyword.get(options, :locale, Localize.get_locale())
    type = Keyword.get(options, :type, :format)
    style = Keyword.get(options, :style, :abbreviated)

    with {:ok, calendar} <- validate_calendar(calendar),
         {:ok, locale} <- Localize.validate_locale(locale),
         {:ok, type} <- validate_type(type),
         {:ok, style} <- validate_style(style),
         {:ok, month_names} <- Localize.Calendar.months(locale, calendar) do
      get_in(month_names, [type, style])
    end
  end

  def month_names(_calendar, options) do
    {:error, invalid_argument(:month_names, 2, :options, options)}
  end

  # What `localize/3` names a part of: a day period key for `:day_periods`,
  # and otherwise a map whose calendar, where it has one, is a calendar.
  defp localizable(_day_period, :day_periods) do
    :ok
  end

  defp localizable(%{} = datetime, _part) do
    calendar = Map.get(datetime, :calendar)

    if is_nil(calendar) or answering_calendar?(calendar) do
      :ok
    else
      {:error, invalid_calendar_error(calendar)}
    end
  end

  defp localizable(datetime, _part) do
    {:error, invalid_argument(:localize, 3, :date, datetime)}
  end

  @doc false
  # A date, time or date-time in another calendar with the same fields,
  # through its own module's conversion; a map that is not a struct is
  # only relabelled. Anything else is an argument `function` does not take.
  def with_calendar(value, calendar, function \\ {__MODULE__, :localize, 3})

  def with_calendar(%Date{} = date, calendar, _function) do
    convert_date(date, calendar)
  end

  def with_calendar(%NaiveDateTime{} = naive_datetime, calendar, _function) do
    NaiveDateTime.convert(naive_datetime, calendar)
  end

  def with_calendar(%DateTime{} = datetime, calendar, _function) do
    DateTime.convert(datetime, calendar)
  end

  def with_calendar(%Time{} = time, calendar, _function) do
    Time.convert(time, calendar)
  end

  def with_calendar(%{} = map, calendar, _function) when not is_struct(map) do
    {:ok, Map.put(map, :calendar, calendar)}
  end

  def with_calendar(other, _calendar, {module, function, arity}) do
    {:error,
     Calendrical.InvalidArgumentError.exception(
       function: {module, function, arity},
       argument: :date,
       value: other
     )}
  end

  defp validate_part(part) do
    if part in @valid_parts do
      {:ok, part}
    else
      {:error, Calendrical.InvalidPartError.exception(part: part, valid_parts: @valid_parts)}
    end
  end

  defp validate_type(type) do
    if type in @valid_types do
      {:ok, type}
    else
      {:error, Calendrical.InvalidTypeError.exception(type: type, valid_types: @valid_types)}
    end
  end

  defp validate_style(style) do
    if style in @valid_styles do
      {:ok, style}
    else
      {:error, Calendrical.InvalidStyleError.exception(style: style, valid_styles: @valid_styles)}
    end
  end

  @doc false
  # Shifts a date as ISO 8601 (`Calendar.ISO.shift_date/4`) and ECMA-262
  # Temporal's `NonISODateAdd` shift one: the years keep the month by its
  # name, the months count on from it, the day is brought into the month
  # reached once, and then the weeks and days are added. So 29 February 2024
  # and a year and a month is 29 March 2025, where bringing the day into
  # February 2025 on the way would lose it.
  def shift_date(year, month, day, calendar, duration) do
    # `Date.shift/2` reads a date back from `c:Calendar.shift_date/4`, which
    # cannot answer an error tuple, so what is no date raises.
    unless calendar.valid_date?(year, month, day) do
      raise Calendrical.InvalidDateError, calendar: calendar, value: {year, month, day}
    end

    %Duration{year: years, month: months, week: weeks, day: days} = date_duration(duration)

    {year, month, day}
    |> shift_months(calendar, years, months)
    |> shift_days(calendar, weeks, days)
  end

  defp shift_months(date, _calendar, 0, 0) do
    date
  end

  defp shift_months({year, month, day}, calendar, years, months) do
    cond do
      week_based?(calendar) ->
        # A calendar of weeks keeps its week in the new year and shifts by
        # months from the week and day of the month, placing the day once.
        {year, month, day}
        |> plus_unless_zero(calendar, :years, years)
        |> plus_unless_zero(calendar, :months, months)

      Calendrical.Base.Common.composite?(calendar) ->
        # A composite calendar adds the years and months itself, in the
        # calendar in effect on the date: the first of a month is no date
        # of it where a change of calendar begins the month part of the
        # way through.
        calendar.shift_months(year, month, day, years, months)

      true ->
        # The years move the month by a whole number of months, measured from
        # the first of the month, which every month has: twelve a year, or the
        # months of the years crossed where a lunisolar month keeps its name.
        # The date is shifted by those months and the months asked for in one
        # step, so the calendar brings the day into the month reached once, as
        # its `shift/6` does for a shorter month.
        {year_on, month_on, _first} = plus_unless_zero({year, month, 1}, calendar, :years, years)
        months = calendar.diff({year, month, 1}, {year_on, month_on, 1}, :months) + months
        plus_unless_zero({year, month, day}, calendar, :months, months)
    end
  end

  defp shift_days(date, calendar, weeks, days) do
    date
    |> plus_unless_zero(calendar, :weeks, weeks)
    |> plus_unless_zero(calendar, :days, days)
  end

  defp plus_unless_zero(date, _calendar, _date_part, 0) do
    date
  end

  defp plus_unless_zero({year, month, day}, calendar, date_part, increment) do
    calendar.shift(year, month, day, date_part, increment, clamp: true)
  end

  defp week_based?(calendar) do
    function_exported?(calendar, :calendar_base, 0) and calendar.calendar_base() == :week
  end

  @doc false
  def shift_naive_datetime(
        year,
        month,
        day,
        hour,
        minute,
        second,
        microsecond,
        calendar,
        duration
      ) do
    %Duration{
      year: years,
      month: months,
      week: weeks,
      day: days,
      hour: hours,
      minute: minutes,
      second: seconds,
      microsecond: microseconds
    } = duration

    # The date is shifted as `shift_date/5` shifts it, by its calendar's
    # arithmetic, and then the clock by the time units, which have a fixed
    # length.
    {year, month, day} =
      {year, month, day}
      |> shift_months(calendar, years, months)
      |> shift_days(calendar, weeks, days)

    Enum.reduce(
      [second: hours * 3600 + minutes * 60 + seconds, microsecond: microseconds],
      {year, month, day, hour, minute, second, microsecond},
      fn
        {_, 0}, naive_datetime ->
          naive_datetime

        {time_unit, value}, naive_datetime ->
          shift_time_unit(naive_datetime, calendar, value, time_unit)
      end
    )
  end

  defp shift_time_unit(
         {year, month, day, hour, minute, second, microsecond},
         calendar,
         value,
         unit
       )
       when unit in [:second, :millisecond, :microsecond, :nanosecond] or is_integer(unit) do
    {value, precision} = shift_time_unit_values(value, microsecond)

    {year, month, day, hour, minute, second, {ms_value, _}} =
      calendar.naive_datetime_to_iso_days(year, month, day, hour, minute, second, microsecond)
      |> shift_time_unit(calendar, value, unit)
      |> calendar.naive_datetime_from_iso_days()

    {year, month, day, hour, minute, second, {ms_value, precision}}
  end

  defp shift_time_unit({_days, _day_fraction} = iso_days, _calendar, value, unit)
       when unit in [:second, :millisecond, :microsecond, :nanosecond] or is_integer(unit) do
    ppd = System.convert_time_unit(86_400, :second, unit)
    Calendar.ISO.add_day_fraction_to_iso_days(iso_days, value, ppd)
  end

  defp shift_time_unit_values({0, _}, {_, original_precision}) do
    {0, original_precision}
  end

  defp shift_time_unit_values({ms_value, ms_precision}, {_, _}) do
    {ms_value, ms_precision}
  end

  defp shift_time_unit_values(value, {_, original_precision}) do
    {value, original_precision}
  end

  # A date has no clock to shift, and the `Calendar` callback has no error to
  # return, so a time unit raises as `Calendar.ISO.shift_date/4` raises;
  # `Date.shift/2` rejects one before it reaches the calendar.
  defp date_duration(
         %Duration{hour: 0, minute: 0, second: 0, microsecond: {0, _precision}} = duration
       ) do
    duration
  end

  defp date_duration(_duration) do
    raise ArgumentError,
          "cannot shift date by time scale unit. Expected :year, :month, :week, :day"
  end

  @doc """
  Returns an `Enumerable` list of dates of a given precision
  of either `:years`, `:quarters`, `:months`, `:weeks` or
  `:days`.

  ### Arguments

  * `date_from` is a any `t:Calendar.date/0` that is the start of the
    sequence.

  * `date_to_or_count` is upper bound of the sequence
    as a `t:Calendar.date/0` or the number of dates in the
    sequence to be generated.

  * `precision` is one of `:years`, `:quarters`,
    `:months`, `:weeks` or `:days`.

  The sequence is generated starting with `date_from` until the next date
  in the sequence would be after `date_to`.

  ### Notes

  The sequence can be in ascending or descending date order
  based upon whether `date_from` is greater than `date_to`.

  ### Returns

  * A list of dates.

  * `{:error, exception}` for a `precision` that is not known, a
    `Calendrical.InvalidPartError`, for dates in two calendars, a
    `Calendrical.IncompatibleCalendarError`, or for a `date_from` that is
    not a `t:Date.t/0` or a `date_to_or_count` that is neither a date nor
    a count, a `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> d = ~D[2019-01-31]
      ~D[2019-01-31]
      iex> d2 = ~D[2019-05-31]
      ~D[2019-05-31]
      iex> Calendrical.interval(d, 3, :months)
      [~D[2019-01-31], ~D[2019-02-28], ~D[2019-03-31]]
      iex> Calendrical.interval(d, d2, :months)
      [~D[2019-01-31], ~D[2019-02-28], ~D[2019-03-31],
       ~D[2019-04-30], ~D[2019-05-31]]

  """
  @spec interval(date_from :: Date.t(), date_to_or_count :: Date.t() | non_neg_integer, precision) ::
          list(Date.t()) | {:error, Exception.t()}

  def interval(%Date{} = date_from, count, precision)
      when is_integer(count) and precision in @valid_precision do
    {shift_unit, multiplier} = precision_to_shift(precision)

    for i <- 0..(count - 1)//1 do
      Date.shift(date_from, [{shift_unit, i * multiplier}])
    end
  end

  def interval(
        %Date{calendar: calendar} = date_from,
        %Date{calendar: calendar} = date_to,
        precision
      )
      when precision in @valid_precision do
    if compare_days(date_from, date_to) == :lt do
      calculate_interval(date_from, date_from, date_to, precision, 1)
    else
      calculate_interval(date_to, date_to, date_from, precision, 1)
      |> Enum.reverse()
    end
  end

  def interval(date_from, date_to_or_count, precision) do
    {:error, interval_error(:interval, date_from, date_to_or_count, precision)}
  end

  defp calculate_interval(date_origin, date_from, date_to, precision, iteration) do
    if compare_days(date_from, date_to) in [:lt, :eq] do
      {shift_unit, multiplier} = precision_to_shift(precision)
      next_date = Date.shift(date_origin, [{shift_unit, iteration * multiplier}])
      [date_from | calculate_interval(date_origin, next_date, date_to, precision, iteration + 1)]
    else
      []
    end
  end

  # Which of two dates is the earlier day, by the days their calendars count
  # (`Date.diff/2`). `Date.compare/2` orders two dates of one calendar by
  # their fields and never asks the calendar, and the fields are not in the
  # order of the days where a year turns after its first month: in
  # `Calendrical.Julian.March25`, 1 January follows 31 December of the same
  # year.
  defp compare_days(date, other) do
    case Date.diff(date, other) do
      0 -> :eq
      days when days < 0 -> :lt
      _days -> :gt
    end
  end

  defp precision_to_shift(:years) do
    {:year, 1}
  end

  defp precision_to_shift(:quarters) do
    {:month, 3}
  end

  defp precision_to_shift(:months) do
    {:month, 1}
  end

  defp precision_to_shift(:weeks) do
    {:week, 1}
  end

  defp precision_to_shift(:days) do
    {:day, 1}
  end

  @doc """
  Returns the whole number of years, quarters, months, weeks or days
  from one date to another, in the dates' own calendar.

  `diff/3` is the inverse of adding periods to a date: the count is the
  largest number of `date_part`s that can be added to the earlier date —
  a day that a shorter month lacks becoming that month's last day, as
  `Date.shift/2` does — without passing the later date, and it is negative
  when `date_to` is before `date_from`. `Date.diff/2` answers the same
  question in days.

  ### Arguments

  * `date_from` and `date_to` are `t:Calendar.date/0` values in the same
    calendar. A `Calendar.ISO` date counts as a `Calendrical.Gregorian`
    one.

  * `date_part` is one of `:years`, `:quarters`, `:months`, `:weeks` or
    `:days`.

  ### Returns

  * The whole number of `date_part`s from `date_from` to `date_to`, as an
    integer.

  * `{:error, %Calendrical.IncompatibleCalendarError{}}` when the dates
    are in different calendars.

  * `{:error, %Calendrical.InvalidPartError{}}` when `date_part` is not
    one of the five.

  * `{:error, %Calendrical.MissingFieldsError{}}` when a date lacks a
    year, month or day, and `{:error,
    %Calendrical.InvalidCalendarModuleError{}}` when its calendar is not
    a Calendrical calendar.

  ### Examples

      iex> Calendrical.diff(~D[2026-01-01], ~D[2027-04-01], :months)
      15

      iex> Calendrical.diff(~D[2026-01-01], ~D[2027-04-01], :years)
      1

      iex> Calendrical.diff(~D[2027-04-01], ~D[2026-01-01], :months)
      -15

      iex> Calendrical.diff(~D[2026-01-31], ~D[2026-02-28], :months)
      1

  A Hebrew leap year has thirteen months:

      iex> {:ok, from} = Date.new(5784, 1, 1, Calendrical.Hebrew)
      iex> {:ok, to} = Date.new(5786, 1, 1, Calendrical.Hebrew)
      iex> Calendrical.diff(from, to, :months)
      25

  """
  @spec diff(Calendar.date(), Calendar.date(), :years | :quarters | :months | :weeks | :days) ::
          integer() | {:error, Exception.t()}
  def diff(date_from, date_to, date_part)

  def diff(date_from, date_to, date_part)
      when is_full_date(date_from) and is_full_date(date_to) and date_part in @valid_precision do
    {year_from, month_from, day_from, calendar} = date_fields(date_from)
    {year_to, month_to, day_to, calendar_to} = date_fields(date_to)

    cond do
      calendar != calendar_to ->
        {:error, Calendrical.IncompatibleCalendarError.exception(from: calendar, to: calendar_to)}

      not (Code.ensure_loaded?(calendar) and function_exported?(calendar, :diff, 3)) ->
        {:error, invalid_calendar_error(calendar)}

      true ->
        calendar.diff({year_from, month_from, day_from}, {year_to, month_to, day_to}, date_part)
    end
  end

  def diff(date_from, date_to, date_part)
      when is_full_date(date_from) and is_full_date(date_to) do
    {:error,
     Calendrical.InvalidPartError.exception(part: date_part, valid_parts: @valid_precision)}
  end

  def diff(date_from, date_to, _date_part) do
    date =
      if full_date?(date_from) do
        date_to
      else
        date_from
      end

    {:error,
     missing_date_error(
       "Calendrical.diff/3",
       field(date, :year),
       field(date, :month),
       field(date, :day)
     )}
  end

  defp full_date?(date) when is_full_date(date) do
    true
  end

  defp full_date?(_date) do
    false
  end

  defp field(%{} = date, key) do
    Map.get(date, key)
  end

  defp field(_not_a_map, _key) do
    nil
  end

  @doc """
  Returns an a `Stream` function than can be lazily
  enumerated.

  This function has the same arguments and provides
  the same functionality as `interval/3` except that
  it is lazily evaluated.

  ### Arguments

  * `date_from` is a any `t:Calendar.date/0` that is the start of the
    sequence.

  * `date_to_or_count` is upper bound of the sequence
    as a `t:Calendar.date/0` or the number of dates in the
    sequence to be generated.

  * `precision` is one of `:years`, `:quarters`,
    `:months`, `:weeks` or `:days`.

  The sequence is generated starting with `date_from` until the next date
  in the sequence would be after `date_to`.

  ### Notes

  The sequence can be in ascending or descending date order
  based upon whether `date_from` is greater than `date_to`.

  ### Returns

  * A list of dates.

  * `{:error, exception}` for a `precision` that is not known, a
    `Calendrical.InvalidPartError`, for dates in two calendars, a
    `Calendrical.IncompatibleCalendarError`, or for a `date_from` that is
    not a `t:Date.t/0` or a `date_to_or_count` that is neither a date nor
    a count, a `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> d = ~D[2019-01-31]
      ~D[2019-01-31]
      iex> d2 = ~D[2019-05-31]
      ~D[2019-05-31]
      iex> Calendrical.interval_stream(d, 3, :months) |> Enum.to_list
      [~D[2019-01-31], ~D[2019-02-28], ~D[2019-03-31]]
      iex> Calendrical.interval_stream(d, d2, :months) |> Enum.to_list
      [~D[2019-01-31], ~D[2019-02-28], ~D[2019-03-31],
       ~D[2019-04-30], ~D[2019-05-31]]

  """
  @spec interval_stream(
          date_from :: Date.t(),
          date_to_or_count :: Date.t() | non_neg_integer,
          precision
        ) :: fun | {:error, Exception.t()}

  def interval_stream(%Date{} = date_from, count, precision)
      when is_integer(count) and count >= 0 and precision in @valid_precision do
    Stream.resource(
      fn ->
        {date_from, 0, count, precision}
      end,
      fn {date_from, iteration, count, precision} ->
        if iteration == count do
          {:halt, date_from}
        else
          {shift_unit, multiplier} = precision_to_shift(precision)
          next_date = Date.shift(date_from, [{shift_unit, iteration * multiplier}])
          {[next_date], {date_from, iteration + 1, count, precision}}
        end
      end,
      fn _ ->
        :ok
      end
    )
  end

  def interval_stream(
        %Date{calendar: calendar} = date_from,
        %Date{calendar: calendar} = date_to,
        precision
      )
      when precision in @valid_precision do
    if compare_days(date_from, date_to) == :gt do
      interval_stream_backward(date_from, date_to, precision)
    else
      interval_stream_forward(date_from, date_to, precision)
    end
  end

  def interval_stream(date_from, date_to_or_count, precision) do
    {:error, interval_error(:interval_stream, date_from, date_to_or_count, precision)}
  end

  # The reason no interval runs from `date_from`: a precision that is not
  # known, a start that is no date, an end in another calendar, or an end
  # that is neither a date nor a count of dates.
  defp interval_error(_function, _date_from, _date_to_or_count, precision)
       when precision not in @valid_precision do
    Calendrical.InvalidPartError.exception(part: precision, valid_parts: @valid_precision)
  end

  defp interval_error(function, date_from, _date_to_or_count, _precision)
       when not is_struct(date_from, Date) do
    invalid_argument(function, 3, :date_from, date_from)
  end

  defp interval_error(_function, %Date{calendar: from}, %Date{calendar: to}, _precision) do
    Calendrical.IncompatibleCalendarError.exception(from: from, to: to)
  end

  defp interval_error(function, _date_from, date_to_or_count, _precision) do
    invalid_argument(function, 3, :date_to_or_count, date_to_or_count)
  end

  defp interval_stream_forward(date_from, date_to, precision)
       when precision in @valid_precision do
    Stream.resource(
      fn ->
        {date_from, date_to, precision, 0}
      end,
      fn {date_from, date_to, precision, iteration} ->
        {shift_unit, multiplier} = precision_to_shift(precision)
        next_date = Date.shift(date_from, [{shift_unit, iteration * multiplier}])

        if compare_days(next_date, date_to) == :gt do
          {:halt, next_date}
        else
          {[next_date], {date_from, date_to, precision, iteration + 1}}
        end
      end,
      fn _ -> :ok end
    )
  end

  defp interval_stream_backward(date_from, date_to, precision)
       when precision in @valid_precision do
    Stream.resource(
      fn ->
        {date_from, date_to, precision, 0}
      end,
      fn {date_from, date_to, precision, iteration} ->
        {shift_unit, multiplier} = precision_to_shift(precision)
        next_date = Date.shift(date_from, [{shift_unit, -(iteration * multiplier)}])

        if compare_days(next_date, date_to) == :lt do
          {:halt, next_date}
        else
          {[next_date], {date_from, date_to, precision, iteration + 1}}
        end
      end,
      fn _ -> :ok end
    )
  end

  @doc """
  Returns the number of days since the start
  of the epoch.

  The start of the epoch is the date 0000-01-01.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * The integer number of days since the epoch
    for the given `date`.

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, for a map without a year, month
    and day, a `Calendrical.MissingFieldsError`, for a calendar that is
    not a calendar module, a `Calendrical.InvalidCalendarModuleError`, or
    for a date its calendar does not have, a `Calendrical.InvalidDateError`.

  ### Examples

      iex> Calendrical.date_to_iso_days(~D[2019-01-01])
      737425

      iex> Calendrical.date_to_iso_days(~D[0001-01-01])
      366

      iex> Calendrical.date_to_iso_days(~D[0000-01-01])
      0

  """
  @spec date_to_iso_days(Date.t()) :: iso_day_number() | {:error, Exception.t()}

  def date_to_iso_days(%{calendar: Calendar.ISO, year: year, month: month, day: day} = date)
      when is_integer(year) and is_integer(month) and is_integer(day) do
    if Calendar.ISO.valid_date?(year, month, day) do
      Calendar.ISO.date_to_iso_days(year, month, day)
    else
      {:error, Calendrical.InvalidDateError.exception(calendar: Calendar.ISO, value: date)}
    end
  end

  def date_to_iso_days(date) when is_full_date(date) do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :date_to_iso_days),
         :ok <- valid_date(calendar, year, month, day) do
      calendar.date_to_iso_days(year, month, day)
    end
  end

  def date_to_iso_days(date) do
    {:error, date_argument_error(:date_to_iso_days, 1, date)}
  end

  @doc """
  Returns a date represented by a number of
  days since the start of the epoch.

  The start of the epoch is the date
  `0000-01-01`.

  ### Arguments

  * `iso_days` is an integer representing the
    number of days since the start of the epoch.

  * `calendar` is any module that implements
    the `Calendar` and `Calendrical` behaviours.

  ### Returns

  * A `t:Calendar.date/0`.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for `iso_days` that
    are not an integer or an `t:Calendar.iso_days/0` tuple.

  ### Examples

      iex> Calendrical.date_from_iso_days(737425, Calendar.ISO)
      ~D[2019-01-01]

      iex> Calendrical.date_from_iso_days(366, Calendar.ISO)
      ~D[0001-01-01]

      iex> Calendrical.date_from_iso_days(0, Calendar.ISO)
      ~D[0000-01-01]

  """
  @spec date_from_iso_days(Calendar.iso_days() | iso_day_number, calendar()) ::
          Date.t() | {:error, Exception.t()}

  def date_from_iso_days({days, _}, calendar) do
    date_from_iso_days(days, calendar)
  end

  def date_from_iso_days(iso_day_number, calendar) when is_integer(iso_day_number) do
    {year, month, day} = Calendar.ISO.date_from_iso_days(iso_day_number)
    date = struct!(Date, year: year, month: month, day: day, calendar: Calendar.ISO)

    with {:ok, _calendar} <- validate_calendar(calendar),
         {:ok, date} <- convert_date(date, calendar) do
      date
    end
  end

  def date_from_iso_days(iso_days, _calendar) do
    {:error, invalid_argument(:date_from_iso_days, 2, :iso_days, iso_days)}
  end

  @doc """
  Returns a `t:Calendar.date/0` from a date tuple of
  `{year, month, day}` and a calendar.

  ### Arguments

  * `{year, month, day}` is a tuple
    representing a date.

  * `calendar` is any module implementing
    the `Calendar` and `Calendrical`
    behaviours. The default is `Calendrical.Gregorian`.

  ### Returns

  * a `t:Calendar.date/0`.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for a date that is
    not a `{year, month, day}` tuple.

  ### Examples

      iex> Calendrical.date_from_tuple({2019, 3, 25}, Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 25, month: 3, year: 2019}

      iex> Calendrical.date_from_tuple({2019, 2, 29}, Calendrical.Gregorian)
      {:error, %Calendrical.InvalidDateError{calendar: Calendrical.Gregorian, value: {2019, 2, 29}}}

  """
  @spec date_from_tuple(
          {Calendar.year(), Calendar.month(), Calendar.day()},
          calendar()
        ) :: Date.t() | {:error, Exception.t()}
  def date_from_tuple(date, calendar \\ Calendrical.Gregorian)

  def date_from_tuple({year, month, day}, calendar) do
    with {:ok, _calendar} <- validate_calendar(calendar) do
      new_date(year, month, day, calendar)
    end
  end

  def date_from_tuple(date, _calendar) do
    {:error, invalid_argument(:date_from_tuple, 2, :date, date)}
  end

  # `Date.new/4`, answering what is no date with an exception rather than
  # its atom.
  defp new_date(year, month, day, calendar)
       when is_integer(year) and is_integer(month) and is_integer(day) do
    case Date.new(year, month, day, calendar) do
      {:ok, date} -> date
      {:error, _not_a_date} -> invalid_date(calendar, {year, month, day})
    end
  end

  defp new_date(year, month, day, calendar) do
    invalid_date(calendar, {year, month, day})
  end

  defp invalid_date(calendar, value) do
    {:error, Calendrical.InvalidDateError.exception(calendar: calendar, value: value)}
  end

  @doc """
  Returns a `t:Calendar.date/0` from a keyword list
  and a calendar.

  ### Arguments

  * `[year: year, month: month, day: day}` is a
    keyword list representing a date.

  * `calendar` is any module implementing
    the `Calendar` and `Calendrical`
    behaviours. The default is `Calendrical.Gregorian`.

  ### Returns

  * a `t:Calendar.date/0` or

  * `{:error, %Calendrical.InvalidDateError{}}` for a date the calendar
    does not have.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  * `{:error, %Calendrical.InvalidArgumentError{}}` for a list that is
    not a keyword list.

  ### Examples

      iex> Calendrical.date_from_list([year: 2019, month: 3, day: 25], Calendrical.Gregorian)
      %Date{calendar: Calendrical.Gregorian, day: 25, month: 3, year: 2019}

      iex> Calendrical.date_from_list([year: 2019, month: 2, day: 29], Calendrical.Gregorian)
      {:error, %Calendrical.InvalidDateError{calendar: Calendrical.Gregorian, value: {2019, 2, 29}}}

  """
  @spec date_from_list(Keyword.t(), calendar()) :: Date.t() | {:error, Exception.t()}
  def date_from_list(list, calendar \\ Calendrical.Gregorian)

  def date_from_list([{atom, _value} | _rest] = list, calendar) when is_atom(atom) do
    with {:ok, _calendar} <- validate_calendar(calendar),
         {:ok, year} <- date_part(list, :year, calendar),
         {:ok, month} <- date_part(list, :month, calendar),
         {:ok, day} <- date_part(list, :day, calendar) do
      new_date(year, month, day, calendar)
    end
  end

  def date_from_list(list, _calendar) do
    {:error, invalid_argument(:date_from_list, 2, :list, list)}
  end

  # A list without one of the date's fields names no date.
  defp date_part(list, key, calendar) do
    case Keyword.fetch(list, key) do
      {:ok, value} -> {:ok, value}
      :error -> invalid_date(calendar, list)
    end
  end

  @doc """
  Returns a `t:Calendar.date/0` from a year, day_of_year
  and a calendar.

  ### Arguments

  * `year` is any integer year that is valid in
    `calendar`.

  * `day_of_year` is any valid ordinal day of
    `year`.

  * `calendar` is any module implementing
    the `Calendar` and `Calendrical`
    behaviours. The default is `Calendrical.Gregorian`.

  ### Returns

  * a `t:Calendar.date/0` or

  * `{:error, %Calendrical.InvalidDateError{}}` for a date the calendar
    does not have.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` for a
    `calendar` that is not a calendar module, such as a CLDR calendar
    type like `:gregorian`.

  ### Examples

      iex> Calendrical.date_from_day_of_year(2019, 32)
      ~D[2019-02-01 Calendrical.Gregorian]

      iex> Calendrical.date_from_day_of_year(2019, 366)
      {:error, %Calendrical.InvalidDateError{calendar: Calendrical.Gregorian, value: [year: 2019, day_of_year: 366]}}

      iex> Calendrical.date_from_day_of_year(1700, 1, Calendrical.Julian.March25)
      ~D[1700-01-01 Calendrical.Julian.March25]

  """
  @spec date_from_day_of_year(Calendar.year(), pos_integer(), calendar()) ::
          Date.t() | {:error, Exception.t()}
  def date_from_day_of_year(year, day_of_year, calendar \\ Calendrical.Gregorian)

  # `Calendar.ISO` has none of this behaviour's callbacks: its year is the
  # Gregorian calendar's, and the date is its own.
  def date_from_day_of_year(year, day_of_year, Calendar.ISO)
      when is_integer(year) and is_integer(day_of_year) and day_of_year > 0 do
    with {:ok, first, last} <- year_days(year, Calendar.ISO) do
      if first + day_of_year - 1 <= last do
        date_at(first + day_of_year - 1, Calendar.ISO)
      else
        invalid_date(Calendar.ISO, year: year, day_of_year: day_of_year)
      end
    end
  end

  def date_from_day_of_year(year, day_of_year, Calendar.ISO) do
    invalid_date(Calendar.ISO, year: year, day_of_year: day_of_year)
  end

  def date_from_day_of_year(year, day_of_year, calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      calendar.date_from_day_of_year(year, day_of_year)
    end
  end

  @doc """
  Returns the day of the week for a given
  `iso_day_number`

  ### Arguments

  * `iso_day_number` is the number of days since the start
    of the epoch.  See `Calendrical.date_to_iso_days/1`.

  ### Returns

  * An integer representing a day of the week where Monday
    is represented by `1` and Sunday is represented by `7`, or

  * `{:error, %Calendrical.InvalidArgumentError{}}` for an
    `iso_day_number` that is not an integer.

  ### Examples

      iex> days = Calendrical.date_to_iso_days(~D[2019-01-01])
      iex> Calendrical.iso_days_to_day_of_week(days) == Calendrical.tuesday()
      true

      iex> days = Calendrical.date_to_iso_days(~D[2026-07-05])
      iex> Calendrical.iso_days_to_day_of_week(days) == Calendrical.sunday()
      true

  """
  @spec iso_days_to_day_of_week(Calendar.iso_days() | Calendar.day()) ::
          day_of_week() | {:error, Exception.t()}
  def iso_days_to_day_of_week({days, _}) do
    iso_days_to_day_of_week(days)
  end

  def iso_days_to_day_of_week(iso_day_number) when is_integer(iso_day_number) do
    # amod keeps the documented 1..7 range: a plain mod returns 0
    # for Sunday, contradicting `sunday/0`.
    Localize.Utils.Math.amod(iso_day_number + 6, 7)
  end

  def iso_days_to_day_of_week(iso_days) do
    {:error, invalid_argument(:iso_days_to_day_of_week, 1, :iso_days, iso_days)}
  end

  @doc """
  Validates if the argument is a Calendrical
  calendar module.

  A calendar is a module that implements Elixir's `Calendar` behaviour
  and the `Calendrical` behaviour (see `calendar_module?/1`). If the
  calendar is `Calendar.ISO`, which implements `Calendar` alone, then
  the validated calendar is returned as `Calendrical.Gregorian`: the
  operational calendar module, whose callbacks answer for a date in
  `Calendar.ISO`. A caller that must keep the module it was given
  validates with this function and goes on with its own module.

  ### Arguments

  * `calendar_module` is a module that implements the `Calendar`
    and `Calendrical` behaviours.

  ### Returns

  * `{:ok, calendar_module}` or

  * `{:error, exception}` where `exception` is an exception struct.

  ### Examples

      iex> Calendrical.validate_calendar(Calendrical.Gregorian)
      {:ok, Calendrical.Gregorian}

      iex> Calendrical.validate_calendar(Calendar.ISO)
      {:ok, Calendrical.Gregorian}

      iex> {:error, %Calendrical.InvalidCalendarModuleError{module: :not_a_calendar}} =
      ...>   Calendrical.validate_calendar(:not_a_calendar)

  """
  @spec validate_calendar(term()) :: {:ok, calendar()} | {:error, Exception.t()}
  def validate_calendar(Calendar.ISO) do
    {:ok, Calendrical.Gregorian}
  end

  def validate_calendar(calendar_module) when is_atom(calendar_module) do
    if calendar_module?(calendar_module) do
      {:ok, calendar_module}
    else
      {:error, invalid_calendar_error(calendar_module)}
    end
  end

  def validate_calendar(other) do
    {:error, invalid_calendar_error(other)}
  end

  @doc """
  Returns the list of CLDR calendar types supported by
  Calendrical.

  The returned types are the names recognised by
  `Localize.validate_cldr_calendar_type/1` and are the valid
  inputs to `calendar_from_cldr_calendar_type/1`.

  ### Returns

  * A list of CLDR calendar type atoms.

  ### Examples

      iex> calendars = Calendrical.supported_cldr_calendar_types()
      iex> :gregorian in calendars and :persian in calendars and :hebrew in calendars
      true

  """
  @spec supported_cldr_calendar_types() :: [atom(), ...]
  def supported_cldr_calendar_types do
    Localize.Calendar.known_calendars()
  end

  @typedoc "The calendars `additional_calendars/0` returns, by IXDTF identifier."
  @type additional_calendars :: %{
          bangla: Calendrical.Bangla,
          bangla_1987: Calendrical.Bangla.Revised1987,
          bangla_2019: Calendrical.Bangla.Revised2019,
          iso8601: Calendrical.ISO,
          iso_week: Calendrical.ISOWeek,
          julian: Calendrical.Julian,
          julian_dec25: Calendrical.Julian.Dec25,
          julian_jan1: Calendrical.Julian.Jan1,
          julian_march1: Calendrical.Julian.March1,
          julian_march25: Calendrical.Julian.March25,
          julian_sept1: Calendrical.Julian.Sept1,
          lunar_japanese: Calendrical.LunarJapanese,
          nrf: Calendrical.NRF,
          reform_england: Calendrical.Reform.England,
          reform_japan: Calendrical.Reform.Japan,
          reform_sweden: Calendrical.Reform.Sweden,
          reform_sweden_transitional: Calendrical.Reform.Sweden.Transitional,
          vietnamese: Calendrical.Vietnamese
        }

  @doc """
  Returns every calendar Calendrical implements that no CLDR calendar type
  resolves to, as a `%{atom => module}` map keyed by its IXDTF `[u-ca=…]`
  identifier.

  Most have no CLDR/BCP 47 calendar identifier: Julian and its year-start
  variants, the reform calendars, NRF, ISO week dates, the Vietnamese and
  Japanese lunisolar calendars, which CLDR files under `chinese`, and the
  Bangla calendar of Bangladesh and its two revisions, named from CLDR's
  `indian`. `:iso8601`,
  which CLDR does define, is the Gregorian calendar with ISO 8601's week
  rules, `Calendrical.ISO`. The identifiers are resolved by
  `calendar_from_cldr_calendar_type/1` ahead of the CLDR lookup, so consumers
  that keep to CLDR identifiers are unaffected. An identifier is written with
  hyphens in the suffix: `:julian_march25` is `[u-ca=julian-march25]`.

  ### Returns

  * A `%{atom => module}` map of the additional calendar identifiers.

  ### Examples

      iex> Calendrical.additional_calendars()[:vietnamese]
      Calendrical.Vietnamese

      iex> Calendrical.additional_calendars()[:julian_march25]
      Calendrical.Julian.March25

      iex> Calendrical.additional_calendars()[:bangla]
      Calendrical.Bangla

  """
  @spec additional_calendars() :: additional_calendars()
  def additional_calendars do
    @additional_calendars
  end

  @doc """
  Resolves the calendar name of a locale's `-u-ca-` extension or an
  IXDTF `[u-ca=…]` suffix to the Calendrical calendar module that
  keeps it.

  This is the boundary at which a calendar name becomes a calendar, and
  the only place Calendrical maps one: everywhere else a calendar is a
  calendar module, and a CLDR calendar type given in its place is an
  error. `calendar_from_locale/1` reads a locale's `-u-ca-` through it,
  and Localize asks it, through `Localize.Calendar.register_provider/1`,
  for the calendar a locale's `-u-ca-` names when a value is in
  `Calendar.ISO`. Several calendars share a CLDR type, so the module it
  gives for a type is not the module a caller's calendar was: never use
  it to turn a calendar's `cldr_calendar_type/0` back into a calendar.

  The names are the CLDR calendar types listed by
  `supported_cldr_calendar_types/0`, as atoms or as the strings a
  language tag writes them in.

  The calendars in `additional_calendars/0` resolve here too, ahead of the
  CLDR lookup — every calendar Calendrical implements that no CLDR type
  reaches, such as `:vietnamese` and `:julian_march25` (`"julian-march25"`),
  and `:iso8601`, the Gregorian calendar with ISO 8601's week rules.

  This is the one table of names. A name has no territory, so `:gregorian`
  is `Calendrical.Gregorian` and `:chinese` is `Calendrical.Chinese`; a
  locale that names them in its `-u-ca-` extension has a territory, and
  `calendar_from_locale/1` refines those two by it.

  ### Arguments

  * `calendar_type` is a CLDR calendar type as an atom
    or string. The string `"gregory"` is accepted as an
    alias for `:gregorian`.

  ### Returns

  * `{:ok, calendar_module}` where `calendar_module`
    is the Calendrical calendar module for the given
    CLDR calendar type, or

  * `{:error, exception}` where `exception` is an
    exception struct.

  ### Examples

      iex> Calendrical.calendar_from_cldr_calendar_type(:gregorian)
      {:ok, Calendrical.Gregorian}

      iex> Calendrical.calendar_from_cldr_calendar_type("gregory")
      {:ok, Calendrical.Gregorian}

      iex> Calendrical.calendar_from_cldr_calendar_type(:persian)
      {:ok, Calendrical.Persian}

      iex> Calendrical.calendar_from_cldr_calendar_type(:islamic_umalqura)
      {:ok, Calendrical.Islamic.UmmAlQura}

      iex> Calendrical.calendar_from_cldr_calendar_type(:ethiopic_amete_alem)
      {:ok, Calendrical.Ethiopic.AmeteAlem}

      iex> Calendrical.calendar_from_cldr_calendar_type(:dangi)
      {:ok, Calendrical.Korean}

      iex> Calendrical.calendar_from_cldr_calendar_type(:julian)
      {:ok, Calendrical.Julian}

      iex> Calendrical.calendar_from_cldr_calendar_type(:iso8601)
      {:ok, Calendrical.ISO}

      iex> Calendrical.calendar_from_cldr_calendar_type("vietnamese")
      {:ok, Calendrical.Vietnamese}

      iex> Calendrical.calendar_from_cldr_calendar_type("reform-england")
      {:ok, Calendrical.Reform.England}

      iex> {:error, %Localize.UnknownCalendarError{}} =
      ...>   Calendrical.calendar_from_cldr_calendar_type(:not_a_calendar)

  """
  @spec calendar_from_cldr_calendar_type(atom() | String.t()) ::
          {:ok, module()} | {:error, Exception.t()}
  def calendar_from_cldr_calendar_type(calendar_type) do
    case additional_calendar(calendar_type) do
      {:ok, calendar_module} ->
        {:ok, calendar_module}

      :error ->
        with {:ok, calendar_type} <- Localize.validate_cldr_calendar_type(calendar_type) do
          cldr_calendar_module(calendar_type)
        end
    end
  end

  # The module a CLDR calendar type resolves to, where it is loaded.
  defp cldr_calendar_module(calendar_type) do
    calendar_module = Calendrical.Preference.calendar_module(calendar_type)

    if is_atom(calendar_module) and Code.ensure_loaded?(calendar_module) do
      {:ok, calendar_module}
    else
      {:error, unknown_calendar_error(calendar_type)}
    end
  end

  # Resolve a non-CLDR calendar identifier (atom or its string form) to its
  # module, without `String.to_atom/1` — the string form is matched against the
  # known identifiers, never converted blindly.
  defp additional_calendar(calendar_type) when is_atom(calendar_type) do
    Map.fetch(@additional_calendars, calendar_type)
  end

  defp additional_calendar(calendar_type) when is_binary(calendar_type) do
    Enum.find_value(@additional_calendars, :error, fn {identifier, module} ->
      if ixdtf_identifier(identifier) == calendar_type do
        {:ok, module}
      end
    end)
  end

  defp additional_calendar(_calendar_type) do
    :error
  end

  # An identifier as the IXDTF suffix writes it, with hyphens for its
  # underscores.
  defp ixdtf_identifier(identifier) do
    identifier |> Atom.to_string() |> String.replace("_", "-")
  end

  #
  # Helpers
  #

  # The fields of a date, or of a map with some of them, and the calendar
  # that answers for it: a calendar module, and an error for anything else
  # given as a date or as its calendar.
  defp extract_date(%{} = date, _function) do
    {year, month, day, calendar} = date_fields(date)

    if answering_calendar?(calendar) do
      {:ok, {year, month, day, calendar}}
    else
      {:error, invalid_calendar_error(calendar)}
    end
  end

  defp extract_date(date, function) do
    {:error, invalid_argument(function, 1, :date, date)}
  end

  # A calendar module. One still being compiled is waited for: a date in
  # one calendar is asked about while another, made from it, compiles.
  defp answering_calendar?(calendar) when is_atom(calendar) do
    calendar_module?(calendar) or
      (match?({:module, _}, Code.ensure_compiled(calendar)) and
         Calendrical.Base.Common.calendar_behaviours?(calendar))
  end

  defp answering_calendar?(_calendar) do
    false
  end

  # A date's fields and its calendar; no calendar, or `Calendar.ISO`, is
  # `Calendrical.Gregorian`.
  defp date_fields(%{} = date) do
    {year, month, day, calendar} =
      {Map.get(date, :year), Map.get(date, :month), Map.get(date, :day), Map.get(date, :calendar)}

    calendar =
      case calendar do
        nil -> Calendrical.Gregorian
        Calendar.ISO -> Calendrical.Gregorian
        calendar -> calendar
      end

    {year, month, day, calendar}
  end

  # The error for a date argument: a map is missing fields a date needs,
  # and anything else, such as a map without a calendar where one is
  # needed, is no date.
  defp date_argument_error(function, _arity, %{} = date) when not is_full_date(date) do
    missing_date_error(
      Atom.to_string(function),
      Map.get(date, :year),
      Map.get(date, :month),
      Map.get(date, :day)
    )
  end

  defp date_argument_error(function, arity, date) do
    invalid_argument(function, arity, :date, date)
  end

  @doc false
  # The error for an argument a function does not take.
  def invalid_argument(function, arity, argument, value) do
    Calendrical.InvalidArgumentError.exception(
      function: {__MODULE__, function, arity},
      argument: argument,
      value: value
    )
  end

  @doc false
  def invalid_calendar_error(calendar_module) do
    Calendrical.InvalidCalendarModuleError.exception(module: calendar_module)
  end

  @doc false
  # A module found loaded is the calendar asked for, or a module that is
  # no calendar. It is asked again rather than taken from an earlier
  # `calendar_module?/1`: another process may have finished creating it
  # since, and a module that was no calendar then is not kept as one.
  def loaded_calendar(calendar_module) do
    if calendar_module?(calendar_module) do
      {:ok, calendar_module}
    else
      {:error, invalid_calendar_error(calendar_module)}
    end
  end

  @doc false
  def calendar_error(calendar_name) do
    Localize.UnknownCalendarError.exception(calendar: calendar_name)
  end

  @doc false
  def offset_to_string(utc, std, zone, format \\ :extended)

  def offset_to_string(0, 0, "Etc/UTC", _format) do
    "Z"
  end

  def offset_to_string(utc, std, _zone, format) do
    total = utc + std
    second = abs(total)
    minute = second |> rem(3600) |> div(60)
    hour = div(second, 3600)
    format_offset(total, hour, minute, format)
  end

  @doc false
  def format_offset(total, hour, minute, :extended) do
    sign(total) <> zero_pad(hour, 2) <> ":" <> zero_pad(minute, 2)
  end

  def format_offset(total, hour, minute, :basic) do
    sign(total) <> zero_pad(hour, 2) <> zero_pad(minute, 2)
  end

  @doc false
  def zone_to_string(0, 0, _abbr, "Etc/UTC") do
    ""
  end

  def zone_to_string(_, _, abbr, zone) do
    " " <> abbr <> " " <> zone
  end

  @doc false
  def sign(total) when total < 0 do
    "-"
  end

  def sign(_) do
    "+"
  end

  @doc false
  def zero_pad(val, count) when val >= 0 do
    num = Integer.to_string(val)
    :binary.copy("0", max(count - byte_size(num), 0)) <> num
  end

  def zero_pad(val, count) do
    "-" <> zero_pad(-val, count)
  end

  @doc false
  def coerce_iso_calendar({:error, _exception} = error) do
    error
  end

  def coerce_iso_calendar(%Date.Range{} = range) do
    Date.range(coerce_iso_calendar(range.first), coerce_iso_calendar(range.last))
  end

  def coerce_iso_calendar(%Date{} = date) do
    case convert_date(date, Calendar.ISO) do
      {:ok, iso_date} -> iso_date
      {:error, _exception} = error -> error
    end
  end

  @doc false
  # An exception rebuilt by its own module with some of its fields changed,
  # as a calendar names itself in an error a shared calculation returned.
  def exception_with(%module{} = exception, fields) do
    exception
    |> Map.from_struct()
    |> Map.delete(:__exception__)
    |> Map.to_list()
    |> Keyword.merge(fields)
    |> module.exception()
  end

  @doc false
  def calendar_name(module) when is_atom(module) do
    Kernel.inspect(module)
  end

  @doc false
  def calendars do
    @calendars
  end

  @doc false
  def missing_date_error(function, year, month, day) do
    Calendrical.MissingFieldsError.exception(
      function: function,
      fields: [year: year, month: month, day: day]
    )
  end

  @doc false
  def missing_year_month_error(function, year, month) do
    Calendrical.MissingFieldsError.exception(
      function: function,
      fields: [year: year, month: month]
    )
  end

  @doc false
  def missing_year_error(function, year) do
    Calendrical.MissingFieldsError.exception(function: function, fields: [year: year])
  end

  @doc false
  def missing_month_error(function, month) do
    Calendrical.MissingFieldsError.exception(function: function, fields: [month: month])
  end

  @doc false
  def missing_day_error(function, day) do
    Calendrical.MissingFieldsError.exception(function: function, fields: [day: day])
  end

  @doc """
  Returns the day of the week for a date.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * An integer day of the week where `1` means `Monday`
    and `7` means `Sunday`, or

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, for a map without a year, month
    and day, a `Calendrical.MissingFieldsError`, or for a date its
    calendar does not have, a `Calendrical.InvalidDateError`.

  ### Examples

      iex> Calendrical.day_of_week(~D[2026-07-05])
      7

  """
  @spec day_of_week(date()) :: Calendar.day_of_week() | {:error, Exception.t()}
  def day_of_week(date) do
    day_of_week(date, :default)
  end

  @doc """
  Returns the day of the week for a date with the
  week starting on a given day.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  * `starting_on` is `:default` or an atom day name
    such as `:monday` or `:sunday`. See `Date.day_of_week/2`.

  ### Returns

  * An integer day of the week relative to `starting_on`, or

  * `{:error, exception}` for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`, for a map without a year, month
    and day, a `Calendrical.MissingFieldsError`, for a date its calendar
    does not have, a `Calendrical.InvalidDateError`, or for a
    `starting_on` that is not `:default` or a day name, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.day_of_week(~D[2026-07-05], :sunday)
      1

  """
  @spec day_of_week(date(), atom()) :: Calendar.day_of_week() | {:error, Exception.t()}
  def day_of_week(date, starting_on) when is_full_date(date) and starting_on in @week_starts do
    with {:ok, {year, month, day, calendar}} <- extract_date(date, :day_of_week),
         :ok <- valid_date(calendar, year, month, day) do
      {day_of_week, _first, _last} = calendar.day_of_week(year, month, day, starting_on)
      day_of_week
    end
  end

  def day_of_week(date, starting_on) when is_full_date(date) do
    {:error, invalid_argument(:day_of_week, 2, :starting_on, starting_on)}
  end

  def day_of_week(date, _starting_on) do
    {:error, date_argument_error(:day_of_week, 2, date)}
  end

  @doc """
  Returns the number of days in the month of a date.

  A month of a calendar of weeks is four or five weeks, as its pattern of weeks gives it, and its last month has one week more in a year of 53 weeks.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * The number of days in the month of `date`, or

  * `{:error, exception}` for a date whose month its year does not have,
    for a map without a year and month, a `Calendrical.MissingFieldsError`,
    or for a `date` that is not a map, a `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.days_in_month(~D[2026-07-05])
      31

      iex> Calendrical.days_in_month(~D[2026-06-16 Calendrical.ISOWeek])
      28

  """
  @spec days_in_month(date()) :: Calendar.day() | {:error, Exception.t()}
  def days_in_month(%{year: year, month: month} = date) do
    with {:ok, {_year, _month, _day, calendar}} <- extract_date(date, :days_in_month) do
      calendar.days_in_month(year, month)
    end
  end

  def days_in_month(%{} = date) do
    {:error,
     missing_year_month_error("days_in_month", Map.get(date, :year), Map.get(date, :month))}
  end

  def days_in_month(date) do
    {:error, invalid_argument(:days_in_month, 1, :date, date)}
  end

  @doc """
  Returns the number of months in the year of a date.

  A calendar of weeks has the twelve months of its pattern of weeks; the weeks in its year are `weeks_in_year/1`.

  ### Arguments

  * `date` is any `t:Calendar.date/0`.

  ### Returns

  * The number of months in the year of `date`, or

  * `{:error, exception}` for a date with no year, a
    `Calendrical.MissingFieldsError`, or for a `date` that is not a map, a
    `Calendrical.InvalidArgumentError`.

  ### Examples

      iex> Calendrical.months_in_year(~D[2026-07-05])
      12

  """
  @spec months_in_year(date()) :: Calendar.month() | {:error, Exception.t()}
  def months_in_year(%{year: year} = date) do
    with {:ok, {_year, _month, _day, calendar}} <- extract_date(date, :months_in_year) do
      calendar.months_in_year(year)
    end
  end

  def months_in_year(%{}) do
    {:error, missing_year_error("months_in_year", nil)}
  end

  def months_in_year(date) do
    {:error, invalid_argument(:months_in_year, 1, :date, date)}
  end

  # Error helpers

  @doc false
  def unknown_calendar_error(calendar) do
    Localize.UnknownCalendarError.exception(calendar: calendar)
  end

  @doc false
  def unknown_territory_error(territory) do
    Localize.UnknownTerritoryError.exception(territory: territory)
  end

  # Calendar data delegation functions

  @doc """
  Returns the era data for a locale and calendar.

  The names are the calendar's own where it names its eras itself
  (`era_names/1`), and otherwise CLDR's for the calendar type its eras
  are counted in.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module. The default is
    `Calendrical.Gregorian`.

  ### Returns

  * `{:ok, map}` where `map` holds the era names keyed by style, then
    era number.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` where `calendar`
    is not a calendar module, such as a CLDR calendar type like
    `:gregorian`, or

  * `{:error, exception}` if the locale is not known or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, eras} = Calendrical.eras(:en, Calendrical.Gregorian)
      iex> eras.wide[1]
      "Anno Domini"

  """
  @spec eras(Localize.locale(), calendar()) :: {:ok, map()} | {:error, Exception.t()}
  def eras(locale \\ Localize.get_locale(), calendar \\ @default_calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      Localize.Calendar.eras(locale, calendar)
    end
  end

  @doc """
  Returns the month name data for a locale and calendar.

  The data is CLDR's for the calendar type the calendar names its
  fields from.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module. The default is
    `Calendrical.Gregorian`.

  ### Returns

  * `{:ok, map}` where `map` holds the month names keyed by context,
    then style, then month.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` where `calendar`
    is not a calendar module, such as a CLDR calendar type like
    `:gregorian`, or

  * `{:error, exception}` if the locale is not known or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, months} = Calendrical.months(:en, Calendrical.Gregorian)
      iex> months.format.wide[1]
      "January"

  """
  @spec months(Localize.locale(), calendar()) :: {:ok, map()} | {:error, Exception.t()}
  def months(locale \\ Localize.get_locale(), calendar \\ @default_calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      Localize.Calendar.months(locale, calendar)
    end
  end

  @doc """
  Returns the day name data for a locale and calendar.

  The data is CLDR's for the calendar type the calendar names its
  fields from.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module. The default is
    `Calendrical.Gregorian`.

  ### Returns

  * `{:ok, map}` where `map` holds the day names keyed by context,
    then style, then ISO day of the week (`1` is Monday).

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` where `calendar`
    is not a calendar module, such as a CLDR calendar type like
    `:gregorian`, or

  * `{:error, exception}` if the locale is not known or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, days} = Calendrical.days(:en, Calendrical.Gregorian)
      iex> days.format.wide[1]
      "Monday"

  """
  @spec days(Localize.locale(), calendar()) :: {:ok, map()} | {:error, Exception.t()}
  def days(locale \\ Localize.get_locale(), calendar \\ @default_calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      Localize.Calendar.days(locale, calendar)
    end
  end

  @doc """
  Returns the quarter name data for a locale and calendar.

  The data is CLDR's for the calendar type the calendar names its
  fields from.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module. The default is
    `Calendrical.Gregorian`.

  ### Returns

  * `{:ok, map}` where `map` holds the quarter names keyed by context,
    then style, then quarter.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` where `calendar`
    is not a calendar module, such as a CLDR calendar type like
    `:gregorian`, or

  * `{:error, exception}` if the locale is not known or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, quarters} = Calendrical.quarters(:en, Calendrical.Gregorian)
      iex> quarters.format.wide[1]
      "1st quarter"

  """
  @spec quarters(Localize.locale(), calendar()) :: {:ok, map()} | {:error, Exception.t()}
  def quarters(locale \\ Localize.get_locale(), calendar \\ @default_calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      Localize.Calendar.quarters(locale, calendar)
    end
  end

  @doc """
  Returns the day period data for a locale and calendar.

  The data is CLDR's for the calendar type the calendar names its
  fields from.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module. The default is
    `Calendrical.Gregorian`.

  ### Returns

  * `{:ok, map}` where `map` holds the day period names keyed by
    context, then style, then period.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` where `calendar`
    is not a calendar module, such as a CLDR calendar type like
    `:gregorian`, or

  * `{:error, exception}` if the locale is not known or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, day_periods} = Calendrical.day_periods(:en, Calendrical.Gregorian)
      iex> day_periods.format.abbreviated.noon
      "noon"

  """
  @spec day_periods(Localize.locale(), calendar()) :: {:ok, map()} | {:error, Exception.t()}
  def day_periods(locale \\ Localize.get_locale(), calendar \\ @default_calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      Localize.Calendar.day_periods(locale, calendar)
    end
  end

  @doc """
  Returns the cyclic year data for a locale and calendar.

  The data is CLDR's for the calendar type the calendar names its
  fields from.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module. The default is
    `Calendrical.Gregorian`.

  ### Returns

  * `{:ok, map}` where `map` holds the names of the years of the
    sexagenary cycle.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` where `calendar`
    is not a calendar module, such as a CLDR calendar type like
    `:gregorian`, or

  * `{:error, exception}` if the locale is not known or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, cyclic_years} = Calendrical.cyclic_years(:en, Calendrical.Chinese)
      iex> cyclic_years.years.format.abbreviated[1]
      "jia-zi"

  """
  @spec cyclic_years(Localize.locale(), calendar()) :: {:ok, map()} | {:error, Exception.t()}
  def cyclic_years(locale \\ Localize.get_locale(), calendar \\ @default_calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      Localize.Calendar.cyclic_years(locale, calendar)
    end
  end

  @doc """
  Returns the month pattern data for a locale and calendar.

  The data is CLDR's for the calendar type the calendar names its
  fields from.

  ### Arguments

  * `locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * `calendar` is a calendar module. The default is
    `Calendrical.Gregorian`.

  ### Returns

  * `{:ok, map}` where `map` holds the patterns that name leap months.

  * `{:error, %Calendrical.InvalidCalendarModuleError{}}` where `calendar`
    is not a calendar module, such as a CLDR calendar type like
    `:gregorian`, or

  * `{:error, exception}` if the locale is not known or has no such
    data for the calendar.

  ### Examples

      iex> {:ok, patterns} = Calendrical.month_patterns(:en, Calendrical.Chinese)
      iex> patterns.format.wide.leap
      [0, "bis"]

      iex> {:error, %Localize.ItemNotFoundError{}} =
      ...>   Calendrical.month_patterns(:en, Calendrical.Gregorian)

  """
  @spec month_patterns(Localize.locale(), calendar()) :: {:ok, map()} | {:error, Exception.t()}
  def month_patterns(locale \\ Localize.get_locale(), calendar \\ @default_calendar) do
    with {:ok, calendar} <- validate_calendar(calendar) do
      Localize.Calendar.month_patterns(locale, calendar)
    end
  end

  # Functions that aid in pattern matching
  # in function heads

  @doc false
  def datetime do
    quote do
      %{
        year: _,
        month: _,
        day: _,
        hour: _,
        minute: _,
        second: _,
        microsecond: _,
        time_zone: _,
        zone_abbr: _,
        utc_offset: _,
        std_offset: _,
        calendar: var!(calendar)
      }
    end
  end

  @doc false
  def naivedatetime do
    quote do
      %{
        year: _,
        month: _,
        day: _,
        hour: _,
        minute: _,
        second: _,
        microsecond: _,
        calendar: var!(calendar)
      }
    end
  end

  @doc false
  def date do
    quote do
      %{
        year: _,
        month: _,
        day: _,
        calendar: var!(calendar)
      }
    end
  end

  @doc false
  def time do
    quote do
      %{
        hour: _,
        minute: _,
        second: _,
        microsecond: _
      }
    end
  end
end
