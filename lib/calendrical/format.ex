defmodule Calendrical.Format do
  @moduledoc """
  Renders Calendrical calendars as years, months, weeks, and days using a
  pluggable formatter.

  `Calendrical.Format` walks a calendar at year, month, or week granularity and
  delegates the actual rendering to a formatter module that implements the
  `Calendrical.Formatter` behaviour. The library ships with HTML and Markdown
  formatters; the default formatter is returned by `default_formatter_module/0`.

  Custom formatters can be added by implementing the `Calendrical.Formatter`
  behaviour (`format_year/3`, `format_month/4`, `format_week/5`, and
  `format_day/4`).

  All entry points (`year/2`, `month/3`) accept a keyword list of options.

  """

  alias Calendrical.Formatter.Options

  @default_format_module Calendrical.Formatter.HTML.Basic

  @default_calendar_css_class "cldr_calendar"

  @doc """
  Returns the default formatter module used when no `:formatter` option is
  given to `year/2` or `month/3`.

  ### Returns

  * The module name of the default HTML formatter.

  ### Examples

      iex> Calendrical.Format.default_formatter_module()
      Calendrical.Formatter.HTML.Basic

  """
  @spec default_formatter_module() :: Calendrical.Formatter.HTML.Basic
  def default_formatter_module do
    @default_format_module
  end

  @doc """
  Returns the default CSS class used by the HTML formatters when wrapping a
  calendar in a container element.

  ### Returns

  * A string. Currently `"cldr_calendar"`.

  ### Examples

      iex> Calendrical.Format.default_calendar_css_class()
      "cldr_calendar"

  """
  @spec default_calendar_css_class() :: String.t()
  def default_calendar_css_class do
    @default_calendar_css_class
  end

  @doc """
  Returns `true` if the given module appears to implement the
  `Calendrical.Formatter` behaviour.

  The check is a runtime duck-typing check: the module is loaded and inspected
  for an exported `format_year/3` function.

  ### Arguments

  * `formatter` is a module name. Any other term is not a formatter.

  ### Returns

  * `true` if the module exports `format_year/3`, otherwise `false`.

  ### Examples

      iex> Calendrical.Format.formatter_module?(Calendrical.Formatter.HTML.Basic)
      true

      iex> Calendrical.Format.formatter_module?(String)
      false

  """
  @spec formatter_module?(term()) :: boolean()
  def formatter_module?(formatter) when is_atom(formatter) do
    Code.ensure_loaded?(formatter) && function_exported?(formatter, :format_year, 3)
  end

  def formatter_module?(_formatter) do
    false
  end

  @doc """
  Formats one calendar year using the configured formatter.

  ### Arguments

  * `year` is the year of the calendar to be formatted.

  * `options` is a keyword list of options.

  ### Options

  * `:calendar` is the Calendrical calendar module to format. Defaults to
    `Calendrical.Gregorian`.

  * `:formatter` is the formatter module. Defaults to the value of
    `default_formatter_module/0`.

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * Any additional formatter-specific options are passed through to the
    formatter callbacks.

  ### Returns

  * The value returned by the `format_year/3` callback of the configured
    formatter. The built-in formatters return a string.

  * `{:error, exception}` if the options are invalid, or a
    `Calendrical.InvalidArgumentError` for a `year` that is not an
    integer or `options` that are not a keyword list.

  ### Examples

      iex> year = Calendrical.Format.year(2019)
      iex> String.starts_with?(year, "<div class=\\"cldr_calendar_year\\">")
      true

      iex> markdown = Calendrical.Format.year(2019, formatter: Calendrical.Formatter.Markdown)
      iex> is_binary(markdown)
      true

  """
  @spec year(Calendar.year(), Keyword.t() | map()) :: any()

  def year(year, options \\ [])

  def year(year, options) when is_integer(year) and is_list(options) do
    with {:ok, options} <- Options.validate_options(options) do
      year(year, options)
    end
  end

  def year(year, %Options{} = options) when is_integer(year) do
    %Options{calendar: calendar, formatter: formatter} = options
    range = 1..month_numbers(calendar, year)

    with {:ok, months} <- months(year, range, options) do
      formatter.format_year(months, year, options)
    end
  end

  def year(year, options) when is_integer(year) do
    {:error, invalid_argument(:year, 2, :options, options)}
  end

  def year(year, _options) do
    {:error, invalid_argument(:year, 2, :year, year)}
  end

  # A month the year does not have — Adar I outside a Hebrew leap year,
  # or a month a calendar reform removed — is left out; any other error is
  # the year's.
  defp months(year, range, options) do
    formatted = for month <- range, do: month(year, month, options)
    error = Enum.find(formatted, &year_error?/1)

    if is_nil(error) do
      {:ok, Enum.reject(formatted, &match?({:error, _reason}, &1))}
    else
      error
    end
  end

  defp year_error?({:error, %Calendrical.InvalidDateError{}}) do
    false
  end

  defp year_error?({:error, _reason}) do
    true
  end

  defp year_error?(_formatted) do
    false
  end

  # The highest month number the year may use: a calendar that numbers
  # its leap month in place (the Hebrew Adar I is month 6 of 13) keeps
  # the leap year's numbers in a common year.
  defp month_numbers(calendar, year) do
    if function_exported?(calendar, :months_in_leap_year, 0) do
      max(calendar.months_in_year(year), calendar.months_in_leap_year())
    else
      calendar.months_in_year(year)
    end
  end

  @doc """
  Formats one calendar month using the configured formatter.

  ### Arguments

  * `year` is the year of the calendar to be formatted.

  * `month` is the month of the calendar to be formatted.

  * `options` is a keyword list of options.

  ### Options

  * `:calendar` is the Calendrical calendar module to format. Defaults to
    `Calendrical.Gregorian`.

  * `:formatter` is the formatter module. Defaults to the value of
    `default_formatter_module/0`.

  * `:locale` is a locale identifier atom, string, or a
    `t:Localize.LanguageTag.t/0`. The default is `Localize.get_locale/0`.

  * Any additional formatter-specific options are passed through to the
    formatter callbacks.

  ### Returns

  * The value returned by the `format_month/4` callback of the configured
    formatter. The built-in formatters return a string.

  * `{:error, exception}` if the options are invalid, or a
    `Calendrical.InvalidArgumentError` for a `year` or `month` that is
    not an integer or `options` that are not a keyword list.

  ### Examples

      iex> month = Calendrical.Format.month(2019, 4)
      iex> String.starts_with?(month, "<table class=\\"cldr_calendar\\">")
      true

      iex> Calendrical.Format.month(2019, 4, formatter: NotAFormatter)
      {:error, %Calendrical.Formatter.UnknownFormatterError{formatter: NotAFormatter}}

  """
  @spec month(Calendar.year(), Calendar.month(), Keyword.t() | map()) :: any()

  def month(year, month, options \\ [])

  def month(year, month, options)
      when is_integer(year) and is_integer(month) and is_list(options) do
    with {:ok, options} <- Options.validate_options(options) do
      month(year, month, options)
    end
  end

  def month(year, month, %Options{} = options) when is_integer(year) and is_integer(month) do
    %Options{calendar: calendar} = options

    with %Date.Range{} = days <- calendar.month(year, month) do
      month(year, month, days, calendar.calendar_base(), options)
    end
  end

  def month(year, month, options) when is_integer(year) and is_integer(month) do
    {:error, invalid_argument(:month, 3, :options, options)}
  end

  def month(year, month, _options) when is_integer(year) do
    {:error, invalid_argument(:month, 3, :month, month)}
  end

  def month(year, _month, _options) do
    {:error, invalid_argument(:month, 3, :year, year)}
  end

  defp month(year, month, %Date.Range{first: date}, :month, options) do
    %Options{formatter: formatter} = options
    range = 0..5

    date
    |> weeks(range, year, month, options)
    |> formatter.format_month(year, month, options)
  end

  # A calendar of weeks' month is the weeks its pattern gives it, the days
  # of its `month/2`: four or five weeks, and one more where a long year's
  # last month takes the extra week.
  defp month(year, _month, %Date.Range{first: date, last: last}, :week, options) do
    %Options{calendar: calendar, formatter: formatter} = options
    month = Calendrical.month_of_year(date)
    weeks_in_month = div(Date.diff(last, date) + 1, calendar.days_in_week())
    range = 0..(weeks_in_month - 1)

    date
    |> weeks(range, year, month, options)
    |> formatter.format_month(year, month, options)
  end

  defp weeks(date, range, year, month, options) do
    for i <- range do
      date
      |> Date.shift(week: i)
      |> week_holding()
      |> week(year, month, options)
    end
  end

  # The week holding `date`, as a row of the month's layout: the calendar's
  # own week where it holds a full week of days, and otherwise (a week cut
  # short at the start or end of its year) the full week from the date's
  # first day of the week, so every row lays out a whole week.
  defp week_holding(date) do
    date
    |> Calendrical.Interval.week()
    |> full_week_holding(date, date.calendar.days_in_week())
  end

  defp full_week_holding(
         %Date.Range{first_in_iso_days: first, last_in_iso_days: last} = week,
         _date,
         days_in_week
       )
       when last - first + 1 == days_in_week do
    week
  end

  defp full_week_holding(_short_week, date, days_in_week) do
    first = Date.shift(date, day: 1 - Date.day_of_week(date, :default))
    Date.range(first, Date.shift(first, day: days_in_week - 1))
  end

  defp week(week, year, month, options) do
    %Options{formatter: formatter} = options
    week_number = Calendrical.week_of_year(week.first)

    days(week, year, month, options)
    |> formatter.format_week(year, month, week_number, options)
  end

  defp days(week, year, month, options) do
    %Options{formatter: formatter} = options

    for date <- week do
      formatter.format_day(date, year, month, options)
    end
  end

  @doc false
  def invalid_formatter_error(formatter) do
    Calendrical.Formatter.UnknownFormatterError.exception(formatter: formatter)
  end

  @doc false
  def invalid_date_error(date) do
    Calendrical.Formatter.InvalidDateError.exception(date: date)
  end

  defp invalid_argument(function, arity, argument, value) do
    Calendrical.InvalidArgumentError.exception(
      function: {__MODULE__, function, arity},
      argument: argument,
      value: value
    )
  end
end
