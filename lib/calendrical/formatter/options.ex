defmodule Calendrical.Formatter.Options do
  @moduledoc false
  @valid_options [
    :locale,
    :calendar,
    :caption,
    :class,
    :day_names,
    :formatter,
    :id,
    :number_system,
    :private,
    :territory,
    :today
  ]

  defstruct @valid_options

  @typedoc """
  Formatter options

  """
  @type t :: %__MODULE__{
          calendar: module(),
          number_system: atom(),
          territory: atom() | String.t(),
          locale: Localize.LanguageTag.t(),
          formatter: module(),
          caption: String.t() | nil,
          class: String.t() | nil,
          id: String.t() | nil,
          today: Date.t(),
          private: any(),
          day_names: [{1..7, String.t()}]
        }

  @doc false
  def validate_options(options) when is_list(options) do
    # Silently ignore :backend if passed (backward compatibility)
    options = Keyword.delete(options, :backend)

    options =
      Enum.reduce_while(@valid_options, options, fn option, options ->
        case validate_option(option, options, Keyword.get(options, option)) do
          {:ok, value} -> {:cont, Keyword.put(options, option, value)}
          other -> {:halt, other}
        end
      end)

    case options do
      {:error, _} = error -> error
      valid_options -> {:ok, struct(__MODULE__, valid_options)}
    end
  end

  # No `:calendar` is the default calendar; one given as `nil` is no
  # calendar module.
  def validate_option(:calendar, options, nil) do
    if Keyword.has_key?(options, :calendar) do
      Calendrical.validate_calendar(nil)
    else
      {:ok, Calendrical.default_calendar()}
    end
  end

  def validate_option(:calendar, _options, Calendar.ISO) do
    {:ok, Calendrical.default_calendar()}
  end

  def validate_option(:calendar, _options, calendar) do
    Calendrical.validate_calendar(calendar)
  end

  def validate_option(:number_system, options, nil) do
    locale = Keyword.get(options, :locale)
    Localize.Number.System.number_system_from_locale(locale)
  end

  def validate_option(:number_system, _options, number_system) do
    Localize.validate_number_system(number_system)
  end

  def validate_option(:territory, options, nil) do
    locale = Keyword.get(options, :locale)
    Localize.Territory.territory_from_locale(locale)
  end

  # An explicit territory option is validated rather than rejected;
  # previously only the nil (derive-from-locale) clause existed and a
  # supplied territory fell through to the invalid-option catch-all.
  def validate_option(:territory, _options, territory) do
    Localize.validate_territory(territory)
  end

  def validate_option(:formatter, _options, nil) do
    {:ok, Calendrical.Format.default_formatter_module()}
  end

  def validate_option(:formatter, _options, formatter) do
    if Calendrical.Format.formatter_module?(formatter) do
      {:ok, formatter}
    else
      {:error, Calendrical.Format.invalid_formatter_error(formatter)}
    end
  end

  def validate_option(:locale, _options, nil) do
    {:ok, Localize.get_locale()}
  end

  def validate_option(:locale, _options, locale) do
    Localize.validate_locale(locale)
  end

  def validate_option(:today, _options, nil) do
    {:ok, Date.utc_today()}
  end

  def validate_option(:today, _options, date) do
    if is_map(date) and Map.has_key?(date, :year) and
         Map.has_key?(date, :month) and Map.has_key?(date, :day) do
      {:ok, date}
    else
      {:error, Calendrical.Format.invalid_date_error(date)}
    end
  end

  def validate_option(:class, _options, nil) do
    {:ok, Calendrical.Format.default_calendar_css_class()}
  end

  def validate_option(:class, _options, class) do
    {:ok, class}
  end

  def validate_option(:caption, _options, nil) do
    {:ok, nil}
  end

  def validate_option(:caption, _options, caption) do
    {:ok, caption}
  end

  def validate_option(:id, _options, nil) do
    {:ok, nil}
  end

  def validate_option(:id, _options, id) do
    {:ok, id}
  end

  def validate_option(:private, _options, nil) do
    {:ok, nil}
  end

  def validate_option(:private, _options, private) do
    {:ok, private}
  end

  def validate_option(:day_names, options, nil) do
    locale = Keyword.get(options, :locale)

    # :calendar is validated before :day_names (see @valid_options
    # order), so by now it is always a calendar module. The probe is a
    # day every calendar covers — year 2000 of the calendar itself may
    # not be (it is past the end of the Umm al-Qura tables) — and a
    # calendar that still cannot take it is an option error.
    calendar = Keyword.get(options, :calendar)

    case Date.convert(~D[2000-01-01], calendar) do
      {:ok, date} ->
        {:ok, Calendrical.localize(date, :days_of_week, locale: locale)}

      {:error, _reason} ->
        {:error,
         Calendrical.Formatter.InvalidOptionError.exception(option: :day_names, value: calendar)}
    end
  end

  day_names =
    quote do
      [{1, _}, {2, _}, {3, _}, {4, _}, {5, _}, {6, _}, {7, _}]
    end

  def validate_option(:day_names, _options, unquote(day_names) = day_names) do
    {:ok, day_names}
  end

  def validate_option(option, _options, any) do
    {:error, Calendrical.Formatter.InvalidOptionError.exception(option: option, value: any)}
  end
end
