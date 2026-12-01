defmodule Calendrical.WeekDataTest do
  # The week data functions return `{:ok, value}`, as Localize 1.12's
  # `Localize.Calendar` functions of the same names do, and find a
  # locale's first day and minimum days as TR35 does.
  use ExUnit.Case, async: true

  @bad_inputs [nil, "", :"", 123, "not a locale or territory", %{}, [1, 2]]

  test "a locale's first day honours -u-fw- and -u-rg-" do
    assert Calendrical.first_day_for_locale("en-u-fw-mon") == {:ok, 1}
    assert Calendrical.first_day_for_locale("en-u-rg-gbzzzz") == {:ok, 1}
    assert Calendrical.first_day_for_locale("en-u-ca-iso8601") == {:ok, 1}
    assert Calendrical.first_day_for_locale(:en) == {:ok, 7}
  end

  test "a locale's minimum days honour -u-rg-" do
    assert Calendrical.min_days_for_locale("en-u-rg-gbzzzz") == {:ok, 4}
    assert Calendrical.min_days_for_locale(:en) == {:ok, 1}
  end

  test "a validated language tag is taken as it is" do
    {:ok, tag} = Localize.validate_locale("en-GB")

    assert Calendrical.first_day_for_locale(tag) == {:ok, 1}
    assert Calendrical.min_days_for_locale(tag) == {:ok, 4}
  end

  test "every function returns an error, never raises, for bad input" do
    functions = [
      &Calendrical.first_day_for_locale/1,
      &Calendrical.min_days_for_locale/1,
      &Calendrical.first_day_for_territory/1,
      &Calendrical.min_days_for_territory/1,
      &Calendrical.weekend/1,
      &Calendrical.weekdays/1
    ]

    for function <- functions, input <- @bad_inputs do
      assert {:error, %_{}} = function.(input), "#{inspect(function)} on #{inspect(input)}"
    end
  end

  test "weekend?/2, weekday?/2 and calendar_for_territory/2 return an error for a bad territory" do
    assert {:error, %Localize.UnknownTerritoryError{}} =
             Calendrical.weekend?(~D[2026-07-03], territory: :ZZZZ)

    assert {:error, %Localize.UnknownTerritoryError{}} =
             Calendrical.weekday?(~D[2026-07-03], territory: :ZZZZ)

    assert {:error, %Localize.UnknownTerritoryError{}} =
             Calendrical.calendar_for_territory(:ZZZZ)
  end

  test "a territory's calendar takes its week rule from the territory" do
    for {territory, first_day, min_days} <- [{:GB, 1, 4}, {:US, 7, 1}, {:IL, 7, 1}] do
      {:ok, calendar} = Calendrical.calendar_for_territory(territory)

      assert calendar.info().weeks == %{first_day: first_day, min_days_in_first_week: min_days},
             inspect(territory)
    end
  end
end
