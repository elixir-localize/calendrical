defmodule Calendrical.CachesTest do
  # Rule 12: what Calendrical keeps is owned by `Calendrical.Supervisor`.
  # The era data is kept in `:persistent_term` when the supervisor starts,
  # and nothing a call does writes there; a module's being a calendar and a
  # calendar's sampled month lengths are kept in `Calendrical.YearCache`'s
  # table. Not async: it clears the table and erases a kept era.
  use ExUnit.Case, async: false

  alias Calendrical.Era

  test "the era data of every CLDR calendar with eras is kept when Calendrical starts" do
    types =
      for {type, %{eras: [_ | _]}} <- Localize.SupplementalData.calendars() do
        type
      end

    assert [_ | _] = types
    assert Enum.reject(types, &:persistent_term.get({Era, &1}, nil)) == []
  end

  test "a call reads the era data it finds, and keeps none it works out" do
    key = {Era, :persian}
    kept = :persistent_term.get(key)

    try do
      :persistent_term.erase(key)
      assert Era.era_data(Calendrical.Persian) == kept
      assert Calendrical.Persian.year_of_era(1403, 1, 1) == {1403, 0}
      assert :persistent_term.get(key, nil) == nil
    after
      Era.keep_era_data()
    end

    assert :persistent_term.get(key) == kept
  end

  test "calls write no Calendrical key to :persistent_term" do
    before = calendrical_keys()

    for calendar <- [Calendrical.Hebrew, Calendrical.Chinese, Calendrical.Reform.England] do
      assert Calendrical.calendar_module?(calendar)
      assert %{} = Calendrical.Month.lengths(calendar)
      assert {:ok, date} = Date.convert(~D[2024-06-01], calendar)
      assert is_binary(Calendrical.localize(date, :month))
    end

    refute Calendrical.calendar_module?(Enum)
    assert calendrical_keys() == before
  end

  test "a module found to be a calendar is kept in the cache table, and one that is not is not" do
    Calendrical.YearCache.clear()

    assert Calendrical.calendar_module?(Calendrical.Hebrew)
    refute Calendrical.calendar_module?(Enum)

    assert :ets.lookup(Calendrical.YearCache, {:calendar_module, Calendrical.Hebrew}) ==
             [{{:calendar_module, Calendrical.Hebrew}, true}]

    assert :ets.lookup(Calendrical.YearCache, {:calendar_module, Enum}) == []
  end

  test "sampled month lengths are kept in the cache table, and declared ones are not" do
    Calendrical.YearCache.clear()

    assert is_nil(Calendrical.Hebrew.info().month_lengths)
    lengths = Calendrical.Month.lengths(Calendrical.Hebrew)

    assert :ets.lookup(Calendrical.YearCache, {:month_lengths, Calendrical.Hebrew}) ==
             [{{:month_lengths, Calendrical.Hebrew}, lengths}]

    declared = Calendrical.Islamic.Rgsa.info().month_lengths
    assert %{} = declared
    assert Calendrical.Month.lengths(Calendrical.Islamic.Rgsa) == declared
    assert :ets.lookup(Calendrical.YearCache, {:month_lengths, Calendrical.Islamic.Rgsa}) == []
  end

  # The `:persistent_term` keys a Calendrical module owns.
  defp calendrical_keys do
    for {key, _value} <- :persistent_term.get(),
        calendrical_key?(key),
        into: MapSet.new() do
      key
    end
  end

  defp calendrical_key?(key) when is_tuple(key) and tuple_size(key) > 0 do
    calendrical_key?(elem(key, 0))
  end

  defp calendrical_key?(key) when is_atom(key) do
    key
    |> inspect()
    |> String.starts_with?("Calendrical")
  end

  defp calendrical_key?(_key) do
    false
  end
end
