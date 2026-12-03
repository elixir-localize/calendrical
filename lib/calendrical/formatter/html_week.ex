defmodule Calendrical.Formatter.HTML.Week do
  @moduledoc false

  @behaviour Calendrical.Formatter

  alias Calendrical.Formatter
  alias Calendrical.Formatter.HTML.Basic
  alias Calendrical.Formatter.Options

  @week_class "week"
  @week_prefix "W"

  @impl true
  defdelegate format_year(formatted_months, year, options), to: Formatter.HTML.Basic

  @impl true
  defdelegate format_day(date, year, month, options), to: Formatter.HTML.Basic

  @impl true
  def format_month(formatted_weeks, year, month, options) do
    %Options{caption: caption, id: id, class: class} = options

    with caption when is_binary(caption) <- caption || Basic.caption(year, month, options),
         {:ok, day_names} <- Basic.day_names(options) do
      day_names = [Basic.day_html(" ", nil) | day_names]
      Basic.month_html(caption, id, class, day_names, formatted_weeks)
    end
  end

  @impl true
  def format_week(formatted_days, _year, _month, week_of_year, options) do
    week_indicator = week_indicator(week_of_year, options)
    Basic.week_html([week_indicator | formatted_days])
  end

  # A calendar that does not number its weeks gets an empty week cell,
  # which keeps the columns aligned.
  defp week_indicator({_year, week_number}, options) when is_integer(week_number) do
    %Options{locale: locale, number_system: number_system} = options

    week_number =
      week_number
      |> Localize.Number.to_string!(locale: locale, number_system: number_system)
      |> lpad

    Basic.day_html(@week_prefix <> week_number, @week_class)
  end

  defp week_indicator(_not_numbered, _options) do
    Basic.day_html(" ", @week_class)
  end

  defp lpad(<<x::bytes-1>>) do
    "0" <> x
  end

  defp lpad(x) do
    x
  end
end
