defmodule Calendrical.CalendarArgumentConformanceTest do
  # Every public function that a caller hands a calendar module directly,
  # because there is no date yet to carry one, refuses anything that is not
  # a calendar module with `{:error, exception}` naming it, and works for a
  # calendar module, `Calendar.ISO` and a composite calendar included.
  #
  # The list of such functions is maintained here and checked against the
  # documented exports, so a new public function with a calendar argument
  # or a `:calendar` option fails this test until it is listed, and then
  # fails again unless it refuses a CLDR calendar type.
  #
  # Functions are not listed when the calendar is not the caller's:
  #
  # * a function of a date reads the calendar from the date it matches;
  #
  # * the modules behind a calendar's callbacks (`Calendrical.Month`,
  #   `Period`, `Week`, `Era`, `Info` and `Shift`) are called by a calendar
  #   with itself;
  #
  # * `Calendrical.new/3` and `Calendrical.Composite.new/2` name the module
  #   they create, and `Calendrical.calendar_module?/1` is the predicate;
  #
  # * `calendar_from_cldr_calendar_type/1`, on `Calendrical` and on every
  #   calendar, is the resolver of a `-u-ca-` or IXDTF calendar name.

  use ExUnit.Case, async: true

  @not_calendars [:gregorian, "gregorian", :hebrew, nil, Enum]
  @calendars [Calendar.ISO, Calendrical.Gregorian, Calendrical.Reform.England]

  @callback_modules [
    Calendrical.Month,
    Calendrical.Period,
    Calendrical.Week,
    Calendrical.Era,
    Calendrical.Info,
    Calendrical.Shift
  ]

  @not_the_callers [
    {Calendrical, :new, 3},
    {Calendrical.Composite, :new, 2},
    {Calendrical, :calendar_module?, 1}
  ]

  test "every public function given a calendar module is listed" do
    listed = MapSet.new(calls(), &elem(&1, 0))
    missing = Enum.reject(calendar_functions(), &MapSet.member?(listed, &1))

    assert match?([], missing),
           "public functions with a calendar argument or a :calendar option " <>
             "that this test does not check: #{inspect(missing)}"
  end

  test "each listed function is a documented public function found by discovery" do
    documented = MapSet.new(calendar_functions())
    unknown = Enum.reject(calls(), &MapSet.member?(documented, elem(&1, 0)))

    assert [] = Enum.map(unknown, &elem(&1, 0))
  end

  test "each listed function refuses what is no calendar module" do
    failures =
      for call <- calls(),
          not_calendar <- @not_calendars,
          failure = refusal_failure(call, not_calendar) do
        failure
      end

    assert match?([], failures), Enum.join(failures, "\n")
  end

  test "each listed function answers for a calendar module" do
    failures =
      for call <- calls(),
          calendar <- @calendars,
          failure = answer_failure(call, calendar) do
        failure
      end

    assert match?([], failures), Enum.join(failures, "\n")
  end

  # A call of each function with the calendar given, how it refuses one
  # that is not a calendar module (by returning `{:error, exception}`, or,
  # for a bang function, by raising), and the error it may return for a
  # calendar where the locale has no such data.
  defp calls do
    [
      {{Calendrical, :convert, 2}, :error, &Calendrical.convert(~D[2024-03-15], &1), nil},
      {{Calendrical, :date_from_day_of_year, 3}, :error,
       &Calendrical.date_from_day_of_year(2024, 75, &1), nil},
      {{Calendrical, :date_from_iso_days, 2}, :error,
       &Calendrical.date_from_iso_days(739_000, &1), nil},
      {{Calendrical, :date_from_list, 2}, :error,
       &Calendrical.date_from_list([year: 2024, month: 3, day: 15], &1), nil},
      {{Calendrical, :date_from_tuple, 2}, :error,
       &Calendrical.date_from_tuple({2024, 3, 15}, &1), nil},
      {{Calendrical, :dates_in_gregorian_year, 4}, :error,
       &Calendrical.dates_in_gregorian_year(&1, 2024, 3, 15), nil},
      {{Calendrical, :first_day_of_year, 2}, :error, &Calendrical.first_day_of_year(2024, &1),
       nil},
      {{Calendrical, :first_gregorian_day_of_year, 2}, :error,
       &Calendrical.first_gregorian_day_of_year(2024, &1), nil},
      {{Calendrical, :last_day_of_year, 2}, :error, &Calendrical.last_day_of_year(2024, &1), nil},
      {{Calendrical, :last_gregorian_day_of_year, 2}, :error,
       &Calendrical.last_gregorian_day_of_year(2024, &1), nil},
      {{Calendrical, :named_month, 3}, :error, &Calendrical.named_month(2024, 3, &1), nil},
      {{Calendrical, :traditional_months, 2}, :error, &Calendrical.traditional_months(2024, &1),
       nil},
      {{Calendrical, :weeks_in_year, 2}, :error, &Calendrical.weeks_in_year(2024, &1), nil},
      {{Calendrical, :month_names, 2}, :error, &Calendrical.month_names(&1), nil},
      {{Calendrical, :validate_calendar, 1}, :error, &Calendrical.validate_calendar(&1), nil},
      {{Calendrical, :eras, 2}, :error, &Calendrical.eras(:en, &1), nil},
      {{Calendrical, :months, 2}, :error, &Calendrical.months(:en, &1), nil},
      {{Calendrical, :days, 2}, :error, &Calendrical.days(:en, &1), nil},
      {{Calendrical, :quarters, 2}, :error, &Calendrical.quarters(:en, &1), nil},
      {{Calendrical, :day_periods, 2}, :error, &Calendrical.day_periods(:en, &1), nil},
      {{Calendrical, :cyclic_years, 2}, :error, &Calendrical.cyclic_years(:en, &1),
       Localize.ItemNotFoundError},
      {{Calendrical, :month_patterns, 2}, :error, &Calendrical.month_patterns(:en, &1),
       Localize.ItemNotFoundError},
      {{Calendrical, :localize, 3}, :error,
       &Calendrical.localize(:am, :day_periods, calendar: &1), nil},
      {{Calendrical, :parse, 2}, :error, &Calendrical.parse("2024-03-15", calendar: &1), nil},
      {{Calendrical, :strftime_options!, 1}, :raise, &Calendrical.strftime_options!(calendar: &1),
       nil},
      {{Calendrical.Date, :parse, 2}, :error, &Calendrical.Date.parse("2024-03-15", calendar: &1),
       nil},
      {{Calendrical.Date, :parse_range, 2}, :error,
       &Calendrical.Date.parse_range({"2024-03-01", "2024-03-15"}, calendar: &1), nil},
      {{Calendrical.DateTime, :parse, 2}, :error,
       &Calendrical.DateTime.parse("2024-03-15T10:00:00", calendar: &1), nil},
      {{Calendrical.Format, :month, 3}, :error, &Calendrical.Format.month(2024, 3, calendar: &1),
       nil},
      {{Calendrical.Format, :year, 2}, :error, &Calendrical.Format.year(2024, calendar: &1), nil},
      {{Calendrical.Interval, :day, 3}, :error, &Calendrical.Interval.day(2024, 75, &1), nil},
      {{Calendrical.Interval, :month, 3}, :error, &Calendrical.Interval.month(2024, 3, &1), nil},
      {{Calendrical.Interval, :quadrimester, 3}, :error,
       &Calendrical.Interval.quadrimester(2024, 1, &1), nil},
      {{Calendrical.Interval, :quarter, 3}, :error, &Calendrical.Interval.quarter(2024, 1, &1),
       nil},
      {{Calendrical.Interval, :semester, 3}, :error, &Calendrical.Interval.semester(2024, 1, &1),
       nil},
      {{Calendrical.Interval, :week, 3}, :error, &Calendrical.Interval.week(2024, 10, &1), nil},
      {{Calendrical.Interval, :year, 2}, :error, &Calendrical.Interval.year(2024, &1), nil}
    ]
  end

  # Why a call does not refuse what is no calendar module, or nil where it
  # does.
  defp refusal_failure({mfa, refusal, call, _no_data}, not_calendar) do
    result = outcome(call, not_calendar)

    if refused?(refusal, result, not_calendar) do
      nil
    else
      "#{inspect(mfa)} given #{inspect(not_calendar)}: #{inspect(result, limit: 5)}"
    end
  end

  defp refused?(:error, {:returned, {:error, exception}}, not_calendar)
       when is_exception(exception) do
    names?(exception, not_calendar)
  end

  defp refused?(:raise, {:raised, %Calendrical.InvalidCalendarModuleError{} = exception}, value) do
    names?(exception, value)
  end

  defp refused?(_refusal, _result, _not_calendar) do
    false
  end

  # The error names the value it was given.
  defp names?(exception, value) do
    exception
    |> Exception.message()
    |> String.contains?(inspect(value))
  end

  # Why a call does not answer for a calendar module, or nil where it does.
  defp answer_failure({mfa, _refusal, call, no_data}, calendar) do
    case outcome(call, calendar) do
      {:returned, {:error, %{__struct__: ^no_data}}} ->
        nil

      {:returned, {:error, _reason} = error} ->
        "#{inspect(mfa)} given #{inspect(calendar)}: #{inspect(error, limit: 5)}"

      {:raised, exception} ->
        "#{inspect(mfa)} given #{inspect(calendar)} raised #{inspect(exception, limit: 5)}"

      {:returned, _answer} ->
        nil
    end
  end

  defp outcome(call, argument) do
    {:returned, call.(argument)}
  rescue
    exception -> {:raised, exception}
  end

  # The documented public functions of Calendrical's documented modules
  # that take a calendar argument (`calendar` or `calendar_module`) or
  # document a `:calendar` option, less the callback modules, the
  # resolvers, the constructors and the predicate.
  defp calendar_functions do
    {:ok, modules} = :application.get_key(:calendrical, :modules)

    for module <- Enum.sort(modules),
        library_module?(module),
        module not in @callback_modules,
        {:docs_v1, _anno, :elixir, _format, module_doc, _meta, docs} <- [Code.fetch_docs(module)],
        module_doc != :hidden,
        {{:function, function, arity}, _anno, signatures, doc, _meta} <- docs,
        doc != :hidden,
        function != :calendar_from_cldr_calendar_type,
        calendar_argument?(signatures, doc),
        {module, function, arity} not in @not_the_callers do
      {module, function, arity}
    end
  end

  defp library_module?(module) do
    source =
      :compile
      |> module.module_info()
      |> Keyword.get(:source)
      |> to_string()

    not String.contains?(source, "/test/")
  end

  defp calendar_argument?(signatures, doc) do
    signature = Enum.join(signatures, " ")

    Regex.match?(~r/[(, ](calendar|calendar_module)[,) ]/, signature) or
      Regex.match?(~r/\* `:calendar`|`:calendar` option/, doc_text(doc))
  end

  defp doc_text(%{"en" => text}) do
    text
  end

  defp doc_text(_doc) do
    ""
  end
end
