defmodule Rookery.Point do
  @moduledoc """
  Checks, when the host starts, that apps have registered the modules the host is going to call.

  A point is a name that the host calls and that an app registers a module for. The host declares
  its points in its config:

      config :rookery, :points,
        report_builder: [behaviour: MyHost.ReportBuilder, stand_in: MyHost.ReportBuilder.None],
        payments: [behaviour: MyHost.Payments, required: true],
        account_deleted: [behaviour: MyHost.AccountDeleted, many: true]

  An app registers its module under the same name:

      config :rookery, :apps,
        reports: [provides: [{:report_builder, Reports.Builder}]]

  The host gets the module from `Rookery.point/1`, or from `Rookery.providers/1` when the point
  allows several.

  Each point has these options:

    * `:behaviour` is the behaviour that lists the functions the host calls. The app's module has
      to declare it with `@behaviour`, so the compiler warns you when a function is missing.
    * `:stand_in` is a module of the host's own that answers when no app in the release has
      registered one. It follows the same behaviour.
    * `required: true` means that some app in the release has to register a module for this point.
      You use it in place of a stand-in.
    * `many: true` means that any number of apps can register a module for this point, including
      none.

  Call `check!/1` when the host starts. If an app registers a name that the host hasn't declared,
  the check finds that too, so an app can't add a point that the host doesn't know about.
  """

  @typedoc "The options of one point."
  @type declaration :: [
          behaviour: module(),
          stand_in: module(),
          required: boolean(),
          many: boolean()
        ]

  @doc "Returns every point the host declared, in the order they were declared."
  @spec declared() :: [{atom(), declaration()}]
  def declared, do: Application.get_env(:rookery, :points, [])

  @doc """
  Checks every point the host declared and every module that apps registered.

  It returns `:ok` when everything is fine. If not, it raises a `Rookery.PointError` that lists all
  of the problems. These are the problems it looks for:

    * A point's behaviour isn't loaded, or isn't a behaviour.
    * A point's stand-in isn't loaded, or is missing one of the behaviour's functions.
    * A point has both a stand-in and `required: true`, or it has neither. A point with
      `many: true` is allowed to have neither.
    * An app registered a name that the host hasn't declared.
    * Two apps registered a module for a point that only takes one, even if only one of the two
      apps is in the release.
    * An app in the release registered a module that isn't loaded, that doesn't declare the point's
      behaviour, or that is missing one of its functions.
    * A point is required and no app in the release has registered a module for it.

  If an app registers a name that you haven't declared in the host yet, you can let it through for
  now with the `:allow_undeclared` option:

      Rookery.Point.check!(allow_undeclared: [:report_builder])
  """
  @spec check!(keyword()) :: :ok
  def check!(opts \\ []) do
    case problems(declared(), Rookery.registered(), &Rookery.present?/1, opts) do
      [] -> :ok
      problems -> raise Rookery.PointError, problems: problems
    end
  end

  @doc """
  Returns the problems that `check!/1` would raise an error for, as a list of sentences.

  It takes the points, the registrations, and a function that says whether an app is in the
  release, so you can use it to test a setup other than the one in your config.
  """
  @spec problems(
          [{atom(), declaration()}],
          [{atom(), Rookery.registration()}],
          (atom() -> boolean()),
          keyword()
        ) :: [String.t()]
  def problems(points, registered, present?, opts \\ []) do
    allowed = Keyword.get(opts, :allow_undeclared, [])
    provided = provided(registered)

    Enum.flat_map(points, &declaration_problems/1) ++
      Enum.flat_map(provided, &undeclared(&1, points, allowed)) ++
      Enum.flat_map(points, &point_problems(&1, provided, present?))
  end

  defp provided(registered) do
    for {app, registration} <- registered,
        {name, module} <- Keyword.get(registration, :provides, []),
        do: {name, app, module}
  end

  defp declaration_problems({name, declaration}) do
    behaviour = declaration[:behaviour]
    stand_in = declaration[:stand_in]
    required = declaration[:required] == true
    many = declaration[:many] == true

    cond do
      not behaviour?(behaviour) ->
        [
          "point #{inspect(name)} names #{inspect(behaviour)} as its behaviour, which is not a loaded behaviour"
        ]

      stand_in && required ->
        [
          "point #{inspect(name)} has both a stand-in and required: true; it takes one or the other"
        ]

      is_nil(stand_in) and not required and not many ->
        ["point #{inspect(name)} has neither a stand-in nor required: true"]

      stand_in ->
        implementation_problems("the stand-in of point #{inspect(name)}", stand_in, behaviour)

      true ->
        []
    end
  end

  defp undeclared({name, app, module}, points, allowed) do
    if Keyword.has_key?(points, name) or name in allowed,
      do: [],
      else: [
        "#{inspect(app)} provides #{inspect(name)} (#{inspect(module)}), a point the host does not declare"
      ]
  end

  defp point_problems({name, declaration}, provided, present?) do
    providers = for {^name, app, module} <- provided, do: {app, module}
    present = Enum.filter(providers, fn {app, _module} -> present?.(app) end)

    shared(name, declaration, providers) ++
      Enum.flat_map(present, &provider_problems(&1, name, declaration[:behaviour])) ++
      unfilled(name, declaration, present)
  end

  defp shared(name, declaration, providers) when length(providers) > 1 do
    if declaration[:many] == true,
      do: [],
      else: [
        "point #{inspect(name)} takes one provider and is provided by " <>
          Enum.map_join(providers, ", ", fn {app, module} ->
            "#{inspect(app)} (#{inspect(module)})"
          end)
      ]
  end

  defp shared(_name, _declaration, _providers), do: []

  defp provider_problems({app, module}, name, behaviour) do
    cond do
      not behaviour?(behaviour) ->
        []

      not Code.ensure_loaded?(module) ->
        ["#{inspect(app)} provides #{inspect(name)} with #{inspect(module)}, which is not loaded"]

      behaviour not in declared_behaviours(module) ->
        [
          "#{inspect(app)} provides #{inspect(name)} with #{inspect(module)}, which does not declare @behaviour #{inspect(behaviour)}"
        ]

      true ->
        implementation_problems(
          "#{inspect(app)}'s provider of #{inspect(name)}",
          module,
          behaviour
        )
    end
  end

  defp unfilled(name, declaration, []) do
    if declaration[:required] == true,
      do: ["point #{inspect(name)} is required and no app in the release provides it"],
      else: []
  end

  defp unfilled(_name, _declaration, _present), do: []

  defp implementation_problems(what, module, behaviour) do
    if Code.ensure_loaded?(module) do
      case missing_calls(module, behaviour) do
        [] -> []
        missing -> ["#{what}, #{inspect(module)}, lacks #{Enum.map_join(missing, ", ", &call/1)}"]
      end
    else
      ["#{what}, #{inspect(module)}, is not loaded"]
    end
  end

  @doc false
  @spec missing_calls(module(), module()) :: [{atom(), arity()}]
  def missing_calls(module, behaviour) do
    optional = behaviour.behaviour_info(:optional_callbacks)

    for {fun, arity} = callback <- behaviour.behaviour_info(:callbacks),
        callback not in optional,
        not function_exported?(module, fun, arity),
        do: callback
  end

  defp behaviour?(module) do
    is_atom(module) and not is_nil(module) and Code.ensure_loaded?(module) and
      function_exported?(module, :behaviour_info, 1)
  end

  defp declared_behaviours(module) do
    module.module_info(:attributes) |> Keyword.get_values(:behaviour) |> List.flatten()
  end

  defp call({fun, arity}), do: "#{fun}/#{arity}"
end
