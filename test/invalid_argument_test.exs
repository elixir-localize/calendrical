defmodule Calendrical.InvalidArgumentTest do
  @moduledoc """
  Every public function that is not a behaviour callback, an internal or
  a `!` function returns, rather than raises, when it is given an
  argument of a kind it does not take: `nil`, `""`, the empty atom, a
  malformed map, a wrong-typed value or an over-long string, in every
  argument at once.

  The behaviour callbacks keep Elixir's `Calendar` contract, and the
  internals (`Calendrical.Month`, `Week`, `Period`, `Era`, `Info`, `Shift`
  and `Calendrical.Lunisolar`) are only called by a calendar with itself.

  """

  use ExUnit.Case, async: true

  @garbage [nil, "", :"", %{}, %{calendar: :not_a_calendar}, -1, 1.5, {:x}, [:x], :gregorian]

  @internals [
    Calendrical.Month,
    Calendrical.Week,
    Calendrical.Period,
    Calendrical.Era,
    Calendrical.Info,
    Calendrical.Shift,
    Calendrical.Lunisolar
  ]

  # Not a declared behaviour callback, but the `add/9` callback
  # `CalendarInterval` steps an interval with, and the supervisor's and the
  # Mix task's entry points.
  @not_api [:add, :start_link, :child_spec, :run]

  test "no public function raises for an argument of the wrong kind" do
    long_string = String.duplicate("x", 5000)

    failures =
      for module <- api_modules(),
          {name, arity} <- api_functions(module),
          value <- [long_string | @garbage],
          message = raises(module, name, List.duplicate(value, arity)),
          not is_nil(message),
          do: "#{inspect(module)}.#{name}/#{arity} with #{inspect(value, limit: 3)}: #{message}"

    assert match?([], failures), Enum.join(failures, "\n")
  end

  test "the error names the function and the argument" do
    assert {:error,
            %Calendrical.InvalidArgumentError{
              function: {Calendrical, :date_to_iso_days, 1},
              argument: :date,
              value: "2024-01-01"
            }} = Calendrical.date_to_iso_days("2024-01-01")

    assert {:error, %Calendrical.InvalidArgumentError{function: {Calendrical.Kday, :nth_kday, 3}}} =
             Calendrical.Kday.nth_kday(~D[2024-11-01], 2, 8)

    assert {:error, %Calendrical.MissingFieldsError{}} = Calendrical.day_of_week(%{year: 2024})

    assert {:error, %Calendrical.InvalidCalendarModuleError{module: :not_a_calendar}} =
             Calendrical.cyclic_year(%{year: 2024, month: 1, day: 1, calendar: :not_a_calendar})
  end

  test "a count of no dates is no dates" do
    assert [] = Calendrical.interval(~D[2024-01-01], 0, :days)

    assert {:error, %Calendrical.InvalidArgumentError{argument: :date_to_or_count}} =
             Calendrical.interval_stream(~D[2024-01-01], -1, :days)
  end

  test "an existing module that is not a calendar is not made a calendar" do
    assert {:error, %Calendrical.InvalidCalendarModuleError{module: Enum}} =
             Calendrical.new(Enum, :month, [])

    assert {:error, %Calendrical.InvalidCalendarModuleError{module: Enum}} =
             Calendrical.Composite.new(Enum, [])
  end

  test "a territory is taken as a string" do
    assert {:ok, Calendrical.Persian} = Calendrical.Preference.calendar_from_territory("IR")
  end

  defp api_modules do
    {:ok, modules} = :application.get_key(:calendrical, :modules)

    Enum.filter(modules, fn module ->
      module not in @internals and library_module?(module) and documented?(module)
    end)
  end

  # A module of the library, not one compiled from `test/support`.
  defp library_module?(module) do
    source = module.module_info(:compile)[:source]
    String.contains?(List.to_string(source), "/lib/")
  end

  defp documented?(module) do
    case Code.fetch_docs(module) do
      {:docs_v1, _, _, _, :hidden, _, _} -> false
      {:docs_v1, _, _, _, _, _, _} -> true
      _no_docs -> false
    end
  end

  defp api_functions(module) do
    {:docs_v1, _, _, _, _, _, docs} = Code.fetch_docs(module)
    callbacks = callbacks(module)

    for {{:function, name, arity}, _, _, doc, _} <- docs,
        doc != :hidden,
        arity > 0,
        {name, arity} not in callbacks,
        name not in @not_api,
        not String.ends_with?(Atom.to_string(name), "!") do
      {name, arity}
    end
  end

  defp callbacks(module) do
    :attributes
    |> module.module_info()
    |> Keyword.get_values(:behaviour)
    |> List.flatten()
    |> Enum.flat_map(&behaviour_callbacks/1)
  end

  defp behaviour_callbacks(behaviour) do
    if function_exported?(behaviour, :behaviour_info, 1) do
      behaviour.behaviour_info(:callbacks)
    else
      []
    end
  end

  # Whether a call raises, and the exception's name if it does. This is
  # the one place a raise is the thing being tested.
  defp raises(module, name, arguments) do
    _result = apply(module, name, arguments)
    nil
  rescue
    exception -> inspect(exception.__struct__)
  end
end
