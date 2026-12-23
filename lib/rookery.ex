defmodule Rookery do
  @moduledoc """
  Rookery lets the apps in a Phoenix umbrella project add things to the main web app, such as
  pages, menu links and settings, without the main web app mentioning any of them by name.

  In these docs, the **host** is the main web app, an **app** is any other app in the umbrella
  that adds something to it, and a **release** is the packaged build that `mix release` makes.

  Each app writes down what it adds in one place, called its registration. This is normal Elixir
  config, kept in a file in the app's own folder, such as `apps/reports/rookery.exs`:

      import Config

      config :rookery, :apps,
        reports: [
          pages: [{:main, "/reports", Reports.IndexLive}],
          links: [{:sidebar, "Reports", "/reports"}],
          settings: [{:report_limit, "Reports kept per account", 100}]
        ]

  The umbrella's `config/config.exs` loads that file from every app:

      for registration <- Path.wildcard(Path.expand("../apps/*/rookery.exs", __DIR__)) do
        import_config registration
      end

  The host adds the pages to its router with `Rookery.Router`. It gets everything else from the
  functions in this module, which leave out any app that isn't in the running release. A page
  whose app isn't in the release gives a 404 response, which `Rookery.Plug` takes care of.

  The [README](readme.html) goes through the whole setup step by step.

  ## What a registration can have

    * `:pages` is a list of `{live_session, path, live_view}`. Each page is added to the
      `live_session` with that name in the host's router. You can add a live action as a fourth
      value, the same way you would with `live/3` in a Phoenix router.
    * `:routes` is a list of `{scope, verb, path, controller, action}`. These are for paths that
      aren't LiveView pages, such as a file download. The host adds them with
      `Rookery.Router.rookery_routes/1`.
    * `:links` is a list of `{place, label, path}`, where the place is a name the host uses for
      one part of its layout, such as `:sidebar`. You can add a list of options as a fourth
      value, and Rookery passes them to the host without changing them.
    * `:settings` is a list of `{key, label, default}`. The current value comes from the app's
      own configuration, and the default is used when there isn't one.
    * `:panels` is a list of `{place, live_component}`. Each panel is shown on a host page, in
      the spot with that name. See `Rookery.Panel`.
    * `:jobs` is a list of scheduled jobs in the format Oban uses for its crontab, which is
      `{expression, worker}` or `{expression, worker, opts}`. See `jobs/0`.
    * `:migrations` is a list of `{repo, path}`, where the path is a migrations folder inside
      the app. See `migrations/1`.
    * `:provides` is a list of `{name, module}`. The host can ask for a module by its name and
      call it, without knowing which app it came from. See `provider/1`.

  ## Points

  The host can also declare the names it calls ahead of time, which are called points. Rookery
  can then check, when the host starts, that every app's module has the functions the host is
  going to call. `Rookery.Point` explains how to set this up.
  """

  @typedoc "What one app adds to the host."
  @type registration :: [
          pages: [{atom(), String.t(), module()} | {atom(), String.t(), module(), atom()}],
          routes: [{atom(), atom(), String.t(), module(), atom()}],
          links: [{atom(), String.t(), String.t()} | {atom(), String.t(), String.t(), keyword()}],
          settings: [{atom(), String.t(), term()}],
          panels: [{atom(), module()}],
          jobs: [{String.t(), module()} | {String.t(), module(), keyword()}],
          migrations: [{module(), String.t()}],
          provides: [{atom(), module()}]
        ]

  @typedoc """
  A link from an app in the running release. `opts` is empty when the link has no options.
  """
  @type link :: %{app: atom(), label: String.t(), path: String.t(), opts: keyword()}

  @typedoc "A panel that an app shows in one spot on a host page."
  @type panel :: %{app: atom(), place: atom(), component: module()}

  @typedoc "A setting from an app in the running release, with its current value."
  @type setting :: %{app: atom(), key: atom(), label: String.t(), value: term()}

  @doc """
  Returns the registration of every app, including the apps that aren't in the running release.
  """
  @spec registered() :: [{atom(), registration()}]
  def registered, do: Application.get_env(:rookery, :apps, [])

  @doc "Returns the registrations of the apps that are in the running release."
  @spec present() :: [{atom(), registration()}]
  def present, do: Enum.filter(registered(), fn {app, _registration} -> present?(app) end)

  @doc """
  Returns `true` when `app` is in the running release.

  Rookery finds this out by checking whether the app is loaded, because a release loads all of its
  apps when it starts.
  """
  @spec present?(atom()) :: boolean()
  def present?(app) when is_atom(app), do: Application.spec(app, :vsn) != nil

  @doc """
  Returns the links for `place`, from the apps in the running release.

  They come back in the order they were registered.
  """
  @spec links(atom()) :: [link()]
  def links(place) when is_atom(place) do
    for {app, registration} <- present(),
        link <- Keyword.get(registration, :links, []),
        {^place, label, path, opts} <- [with_opts(link)],
        do: %{app: app, label: label, path: path, opts: opts}
  end

  defp with_opts({place, label, path}), do: {place, label, path, []}
  defp with_opts({_place, _label, _path, opts} = link) when is_list(opts), do: link

  @doc """
  Returns the panels for `place`, in the order they were registered.

  A panel is left out when its component isn't in the running release.
  """
  @spec panels(atom()) :: [panel()]
  def panels(place) when is_atom(place) do
    for {app, registration} <- registered(),
        {^place, component} <- Keyword.get(registration, :panels, []),
        in_release?(component),
        do: %{app: app, place: place, component: component}
  end

  @doc false
  @spec in_release?(module()) :: boolean()
  def in_release?(module) when is_atom(module) do
    case Application.get_application(module) do
      nil -> false
      app -> present?(app)
    end
  end

  @doc """
  Returns the module that an app registered under `name`, or `nil` when no app in the running
  release has registered one.

  Only one app can register a given name this way. If two apps register the same one, this raises
  an `ArgumentError` that names both apps and their modules. It does this even when only one of
  them is in the release, so you find the mistake whichever release you're working with.
  """
  @spec provider(atom()) :: module() | nil
  def provider(name) when is_atom(name) do
    case for(
           {app, registration} <- registered(),
           {^name, module} <- Keyword.get(registration, :provides, []),
           do: {app, module}
         ) do
      [] ->
        nil

      [{_app, module}] ->
        if in_release?(module), do: module

      providers ->
        raise ArgumentError,
              "#{inspect(name)} is provided by more than one registration: " <>
                Enum.map_join(providers, ", ", fn {app, module} ->
                  "#{inspect(app)} (#{inspect(module)})"
                end)
    end
  end

  @doc """
  Returns the module the host should call for the point `name`.

  This is the module that an app in the running release registered. When there isn't one, it's the
  stand-in that the host declared for the point.

  It raises an `ArgumentError` in three cases:

    * The host hasn't declared a point with this name.
    * The point allows several modules, in which case you need `providers/1`.
    * The point is required and no app in the release has registered a module for it. Calling
      `Rookery.Point.check!/1` when the host starts finds this earlier.
  """
  @spec point(atom()) :: module()
  def point(name) when is_atom(name) do
    declaration = declaration!(name)

    if declaration[:many] == true do
      raise ArgumentError, "point #{inspect(name)} takes several providers; ask providers/1"
    end

    provider(name) || declaration[:stand_in] ||
      raise ArgumentError,
            "point #{inspect(name)} is required and no app in the release provides it"
  end

  @doc """
  Returns every module that the apps in the running release registered for the point `name`.

  This is for points that the host declared with `many: true`, and it raises an `ArgumentError` for
  any other point. The modules come back in the order they were registered, and the list is empty
  when no app has registered one.
  """
  @spec providers(atom()) :: [module()]
  def providers(name) when is_atom(name) do
    if declaration!(name)[:many] != true do
      raise ArgumentError, "point #{inspect(name)} takes one provider; ask point/1"
    end

    for {_app, registration} <- registered(),
        {^name, module} <- Keyword.get(registration, :provides, []),
        in_release?(module),
        do: module
  end

  defp declaration!(name) do
    case Keyword.fetch(Rookery.Point.declared(), name) do
      {:ok, declaration} -> declaration
      :error -> raise ArgumentError, "#{inspect(name)} is not a point the host declares"
    end
  end

  @doc """
  Returns the scheduled jobs of the apps in the running release.

  The jobs are in the format Oban uses for its crontab, so the host can add them to the `:crontab`
  option of Oban's cron plugin before it starts Oban. A job is left out when its worker isn't in
  the release.
  """
  @spec jobs() :: [{String.t(), module()} | {String.t(), module(), keyword()}]
  def jobs do
    for {_app, registration} <- registered(),
        entry <- Keyword.get(registration, :jobs, []),
        in_release?(elem(entry, 1)),
        do: entry
  end

  @doc """
  Returns the migration folders that the apps in the running release registered for `repo`.

  Each one is a full path. Run the host's own migrations first, and then run each of these folders
  with `Ecto.Migrator.run(repo, path, :up, all: true)`.

  Migrations usually run before the release has started. If yours do, call `load_registered/0`
  first.
  """
  @spec migrations(module()) :: [String.t()]
  def migrations(repo) when is_atom(repo) do
    for {app, registration} <- registered(),
        present?(app),
        {^repo, path} <- Keyword.get(registration, :migrations, []),
        do: Application.app_dir(app, path)
  end

  @doc """
  Loads every registered app that is part of the release.

  You need this in a task that runs without starting the release, such as running migrations with
  `eval`. The apps aren't loaded at that point, so without this call Rookery would think that none
  of them are in the release.
  """
  @spec load_registered() :: :ok
  def load_registered do
    _ = Application.load(:rookery)

    for {app, _registration} <- registered() do
      _ = Application.load(app)
    end

    :ok
  end

  @doc """
  Returns the settings of the apps in the running release, each with its current value.

  The value comes from the app's own configuration, and it's the default from the registration when
  the app has nothing configured for that key.
  """
  @spec settings() :: [setting()]
  def settings do
    for {app, registration} <- present(),
        {key, label, default} <- Keyword.get(registration, :settings, []),
        do: %{app: app, key: key, label: label, value: Application.get_env(app, key, default)}
  end
end
