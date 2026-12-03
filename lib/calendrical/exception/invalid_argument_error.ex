defmodule Calendrical.InvalidArgumentError do
  @moduledoc """
  Exception returned when a function is given an argument of a kind it
  does not take, such as `nil` where a date is expected or a string
  where a year is expected.

  ### Fields

  * `:function` — the function that was called, as a
    `{module, name, arity}` tuple.

  * `:argument` — the name of the argument, such as `:date` or `:year`.

  * `:value` — the value it was given.

  """

  use Localize.Message.Sigils,
    backend: Calendrical.Gettext,
    sigils: [domain: "calendrical", context: "argument"]

  defexception [:function, :argument, :value]

  @impl true
  def exception(bindings) when is_list(bindings) do
    struct!(__MODULE__, bindings)
  end

  @impl true
  def message(%__MODULE__{function: function, argument: argument, value: value}) do
    function = function_name(function)
    argument = argument_name(argument)
    value = inspect(value)

    ~t"#{function} cannot take #{value} as its #{argument}"
  end

  # The function is a `{module, name, arity}` tuple; whatever else an
  # exception was built with is shown as it is: a message is no place to
  # raise.
  defp function_name({module, name, arity})
       when is_atom(module) and is_atom(name) and is_integer(arity) and arity >= 0 do
    Exception.format_mfa(module, name, arity)
  end

  defp function_name(function) do
    inspect(function)
  end

  defp argument_name(argument) when is_atom(argument) and not is_nil(argument) do
    Atom.to_string(argument)
  end

  defp argument_name(argument) do
    inspect(argument)
  end
end
