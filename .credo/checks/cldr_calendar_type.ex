defmodule Calendrical.Credo.CldrCalendarType do
  use Credo.Check,
    id: "CAL002",
    base_priority: :high,
    category: :warning,
    explanations: [
      check: """
      A calendar supplied by a caller is a calendar module, never a CLDR
      calendar type (rule 10): `Calendar.ISO` or `Calendrical.Hebrew`, not
      `:gregorian`, `:hebrew` or `"islamic-umalqura"`. The CLDR type is
      derived from the module, with `cldr_calendar_type/0`; several
      calendars share one type, so a type names no calendar.

      Two things are reported:

      * any atom or string literal in a calendar slot: a `calendar:`
        keyword or map key, or the default of a `calendar` argument. A
        calendar module is written as an alias, so a literal there is
        never one;

      * a calendar name, CLDR's or IXDTF's, given as an argument of any
        call. The names are not written here: they are read when the
        check runs from `Localize.Calendar.known_calendars/0` and
        `Calendrical.additional_calendars/0`, with the forms a language
        tag writes them in (`"islamic-umalqura"`, `"gregory"`).

      Both are reported in `iex>` examples of a `@doc` or `@moduledoc` too.

      A calendar name has a place only where one becomes a calendar, the
      resolver of a `-u-ca-` or IXDTF name, and where a calendar declares
      the CLDR data it names its fields from. Those places are listed in
      this check, by function and by option key; nothing is exempted with
      an inline `credo:disable`. The binding of an exception
      (`%UnknownCalendarError{calendar: :bogus}`) names what was refused,
      and is not reported.
      """
    ]

  # The functions whose arguments and bodies may name a calendar: the
  # resolver of a `-u-ca-` or IXDTF calendar name, and its table. A call
  # that reads the table (`Calendrical.additional_calendars()[:julian]`)
  # may name a calendar too.
  @resolvers [
    :calendar_from_cldr_calendar_type,
    :additional_calendars,
    :additional_calendar,
    :cldr_calendar_module,
    :calendar_module,
    :calendar_modules,
    :ixdtf_identifier
  ]

  # The keys by which a calendar declares the CLDR calendars whose data
  # names its fields; a call that reads one (`Keyword.get(options,
  # :cldr_calendar_type, :gregorian)`) may give a CLDR type as its default.
  @declaration_keys [:cldr_calendar_type, :era_calendar_type]

  # The definitions whose head is a pattern, not a call.
  @definitions [:def, :defp, :defmacro, :defmacrop, :defguard, :defguardp]

  # A literal that cannot be a calendar module, and is no calendar name.
  @not_literals [nil, true, false]

  @doc false
  @impl true
  def run(%SourceFile{} = source_file, params) do
    ctx = Context.build(source_file, params, __MODULE__)

    case calendar_names() do
      {:ok, names} ->
        source_file
        |> SourceFile.source()
        |> quoted(source_file.filename)
        |> issues(%{ctx: ctx, names: names, offset: 0, functions: []})

      :error ->
        [names_unavailable(ctx)]
    end
  end

  # The calendar names, as atoms and as the strings a language tag or an
  # IXDTF suffix writes them in, read from the data that defines them.
  defp calendar_names do
    if Code.ensure_loaded?(Localize.Calendar) and Code.ensure_loaded?(Calendrical) do
      types = Localize.Calendar.known_calendars() ++ Map.keys(Calendrical.additional_calendars())
      strings = Enum.flat_map(types, &calendar_strings/1)
      {:ok, MapSet.new(["gregory" | types ++ strings])}
    else
      :error
    end
  end

  defp calendar_strings(type) do
    name = Atom.to_string(type)
    [name, String.replace(name, "_", "-")]
  end

  defp names_unavailable(ctx) do
    format_issue(ctx,
      message:
        "The calendar names could not be read from Localize.Calendar and Calendrical; " <>
          "compile the project before running this check.",
      trigger: "",
      line_no: 1
    )
  end

  # Literals are wrapped with their metadata, so an atom or a string has
  # the line it is on.
  defp quoted(source, file) do
    Code.string_to_quoted(source,
      columns: true,
      file: file,
      literal_encoder: &{:ok, {:__block__, &2, [&1]}}
    )
  end

  defp issues({:ok, ast}, state) do
    {_ast, state} = Macro.traverse(ast, state, &enter/2, &leave/2)
    state.ctx.issues
  end

  defp issues({:error, _reason}, state) do
    state.ctx.issues
  end

  # ── The walk ─────────────────────────────────────────────────────

  # A definition is walked with its name known, so a resolver's body is
  # exempt; its head is a pattern, and is not walked as calls.
  defp enter({definition, meta, [head | body]}, state) when definition in @definitions do
    state = report_head_default(head, state)
    state = %{state | functions: [definition_name(head) | state.functions]}
    {{definition, meta, [{:__block__, [], []} | body]}, state}
  end

  # An exception's `calendar:` binding names what was refused.
  defp enter({:%, _meta, [{:__aliases__, _alias_meta, parts}, _fields]} = node, state)
       when is_list(parts) do
    if exception_alias?(parts) do
      {:skipped, state}
    else
      {node, state}
    end
  end

  defp enter(
         {{:., _dot, [{:__aliases__, _alias, parts}, :exception]}, _meta, _arguments} = node,
         state
       )
       when is_list(parts) do
    if exception_alias?(parts) do
      {:skipped, state}
    else
      {node, state}
    end
  end

  defp enter({:raise, _meta, [{:__aliases__, _alias, _parts}, _bindings]}, state) do
    {:skipped, state}
  end

  defp enter({:@, _meta, [{doc, _doc_meta, [{:__block__, text_meta, [text]}]}]} = node, state)
       when doc in [:doc, :moduledoc] and is_binary(text) do
    {node, report_examples(text, text_meta[:line] || 0, state)}
  end

  defp enter({{:__block__, _meta, [:calendar]}, value} = node, state) do
    {node, report_slot(value, state, "a `calendar:` option or field")}
  end

  defp enter({{:., _dot, [_module, name]}, _meta, arguments} = node, state)
       when is_atom(name) and is_list(arguments) do
    {node, report_arguments(name, arguments, state)}
  end

  defp enter({name, _meta, arguments} = node, state)
       when is_atom(name) and is_list(arguments) do
    if call?(name, length(arguments)) do
      {node, report_arguments(name, arguments, state)}
    else
      {node, state}
    end
  end

  defp enter(node, state) do
    {node, state}
  end

  defp leave({definition, _meta, _arguments} = node, state) when definition in @definitions do
    {node, %{state | functions: tl(state.functions)}}
  end

  defp leave(node, state) do
    {node, state}
  end

  # A local call: neither an operator nor a special form, nor the `@` of
  # an attribute or a block.
  defp call?(name, arity) do
    not Macro.operator?(name, arity) and not Macro.special_form?(name, arity) and
      name not in [:@, :__block__, :__aliases__, :fn, :&, :defmodule, :use, :import, :alias]
  end

  defp definition_name({:when, _meta, [head | _guards]}) do
    definition_name(head)
  end

  defp definition_name({name, _meta, _arguments}) when is_atom(name) do
    name
  end

  defp definition_name(_head) do
    nil
  end

  defp exception_alias?(parts) do
    parts
    |> List.last()
    |> Atom.to_string()
    |> String.ends_with?("Error")
  end

  # ── Reports ──────────────────────────────────────────────────────

  # The default of a `calendar` argument in a function head.
  defp report_head_default({:when, _meta, [head | _guards]}, state) do
    report_head_default(head, state)
  end

  defp report_head_default({_name, _meta, arguments}, state) when is_list(arguments) do
    Enum.reduce(arguments, state, fn
      {:\\, _meta, [{:calendar, _var_meta, context}, value]}, state when is_atom(context) ->
        report_slot(value, state, "the default of a `calendar` argument")

      _argument, state ->
        state
    end)
  end

  defp report_head_default(_head, state) do
    state
  end

  defp report_slot({:__block__, meta, [literal]}, state, slot)
       when (is_atom(literal) and literal not in @not_literals) or is_binary(literal) do
    report(state, meta, literal, slot)
  end

  defp report_slot(_value, state, _slot) do
    state
  end

  # A calendar name given as an argument of a call, outside the resolver
  # and the reading of a calendar's declaration.
  defp report_arguments(name, arguments, state) do
    cond do
      name in @resolvers -> state
      Enum.any?(state.functions, &(&1 in @resolvers)) -> state
      declaration_read?(arguments) -> state
      table_read?(arguments) -> state
      true -> Enum.reduce(arguments, state, &report_name(&1, &2, name))
    end
  end

  defp table_read?([{{:., _dot, [_module, function]}, _meta, _arguments} | _rest]) do
    function in @resolvers
  end

  defp table_read?([{function, _meta, arguments} | _rest]) when is_list(arguments) do
    function in @resolvers
  end

  defp table_read?(_arguments) do
    false
  end

  defp declaration_read?(arguments) do
    Enum.any?(arguments, fn
      {:__block__, _meta, [key]} -> key in @declaration_keys
      _argument -> false
    end)
  end

  defp report_name({:__block__, meta, [literal]}, state, function)
       when is_atom(literal) or is_binary(literal) do
    if MapSet.member?(state.names, literal) do
      report(state, meta, literal, "an argument of #{function}")
    else
      state
    end
  end

  defp report_name(_argument, state, _function) do
    state
  end

  defp report(state, meta, literal, slot) do
    issue =
      format_issue(state.ctx,
        message:
          "A calendar is a calendar module, never a CLDR calendar type: " <>
            "#{inspect(literal)} is given as #{slot}.",
        trigger: inspect(literal),
        line_no: (meta[:line] || 0) + state.offset
      )

    %{state | ctx: put_issue(state.ctx, issue)}
  end

  # ── Examples in documentation ───────────────────────────────────

  # The `iex>` examples of a doc, each parsed and walked as code, with the
  # lines counted from the doc's opening line. An example that does not
  # parse is left to the doctests.
  defp report_examples(text, doc_line, state) do
    text
    |> String.split("\n")
    |> Enum.with_index(doc_line + 1)
    |> examples()
    |> Enum.reduce(state, &report_example/2)
  end

  defp report_example({code, line}, state) do
    case quoted(code, "doc") do
      {:ok, ast} ->
        offset = state.offset

        {_ast, example_state} =
          Macro.traverse(ast, %{state | offset: line - 1}, &enter/2, &leave/2)

        %{example_state | offset: offset}

      {:error, _reason} ->
        state
    end
  end

  # Joins each `iex>` line with the `...>` lines that continue it.
  defp examples(numbered_lines) do
    numbered_lines
    |> Enum.flat_map(&prompt_line/1)
    |> Enum.chunk_while([], &chunk_example/2, &finish_example/1)
    |> Enum.map(fn [{_kind, _code, line} | _rest] = chunk ->
      {Enum.map_join(chunk, "\n", &elem(&1, 1)), line}
    end)
  end

  defp prompt_line({line, number}) do
    case Regex.run(~r/^\s*(iex|\.\.\.)(?:\(\d+\))?>\s?(.*)$/, line) do
      [_line, "iex", code] -> [{:start, code, number}]
      [_line, "...", code] -> [{:continue, code, number}]
      nil -> []
    end
  end

  defp chunk_example({:start, _code, _number} = line, []) do
    {:cont, [line]}
  end

  defp chunk_example({:start, _code, _number} = line, chunk) do
    {:cont, Enum.reverse(chunk), [line]}
  end

  defp chunk_example({:continue, _code, _number} = line, chunk) do
    {:cont, [line | chunk]}
  end

  defp finish_example([]) do
    {:cont, []}
  end

  defp finish_example(chunk) do
    {:cont, Enum.reverse(chunk), []}
  end
end
