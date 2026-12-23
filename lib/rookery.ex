defmodule Rookery do
  @moduledoc """
  One registration per app.

  An app registers itself once, as plain data, under the `:rookery` application's `:apps` key,
  keyed by its own OTP application name:

      import Config

      config :rookery, :apps,
        my_app: [
          pages: [{:main, "/reports", MyApp.ReportsLive}],
          links: [{:sidebar, "Reports", "/reports"}],
          settings: [{:report_limit, "Reports kept per account", 100}]
        ]

  Keep that in a file inside the app (for example `apps/my_app/rookery.exs`) and have the host's
  `config/config.exs` import every such file, so the host never names an app:

      for registration <- Path.wildcard(Path.expand("../apps/*/rookery.exs", __DIR__)) do
        import_config registration
      end

  The host's router writes every registered page in when it is built (`Rookery.Router`). At run
  time a page, link or setting shows only while its app is in the running release
  (`present?/1`); a page whose app is absent answers 404 (`Rookery.Plug`).

  ## A registration

    * `:pages` - `{live_session, path, live_view}`: the page is written into the host's
      `live_session` of that name, so live navigation to and from the host's other pages in it
      needs no reload. `{live_session, path, live_view, action}` opens the page with that live
      action, as Phoenix's `live/3` does, so one page module can serve several paths.
    * `:routes` - `{scope, verb, path, controller, action}`: a controller route the host writes
      into its own scope of that name with `Rookery.Router.rookery_routes/1`, behind that scope's
      pipeline, for a path that is not a LiveView page, such as a form post or a file.
    * `:links` - `{place, label, path}`: a link the host draws at a named place, such as a menu.
      `{place, label, path, opts}` adds a keyword list the host reads as it draws the link, such
      as an icon or a line of text; rookery passes it through untouched.
    * `:settings` - `{key, label, default}`: a setting the host shows. Its value is the app's own
      application env under `key`, else `default`.
    * `:panels` - `{place, live_component}`: a panel that fills a named place on a host page
      (`Rookery.Panel.place/1`). A place no app fills shows nothing.
    * `:jobs` - Oban crontab entries, `{expression, worker}` or `{expression, worker, opts}`,
      that the host adds to its schedule (`jobs/0`).
    * `:migrations` - `{repo, path}`: a migrations folder inside the app that the host runs on
      `repo` after its own (`migrations/1`).
    * `:provides` - `{name, module}`: a module the host calls under a name it knows, such as
      `{:checkout, MyApp.Checkout}`, so host code can ask an app for work without naming it
      (`provider/1`). One name has one provider: two registrations naming it are refused.

  ## Points

  The host may declare the names it calls as points, each with a behaviour and either a stand-in
  or `required: true` (`Rookery.Point`). An app then fills only a point the host declares, its
  module declares the point's behaviour, `point/1` answers with the stand-in when no app in the
  release fills it, and `Rookery.Point.check!/1` refuses at start a provider that is missing, lacks
  a call or fills a point the host never declared.
  """

  @typedoc "One app's registration."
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

  @typedoc "A link a present app brings to a place, with the options it was registered with."
  @type link :: %{app: atom(), label: String.t(), path: String.t(), opts: keyword()}

  @typedoc "A panel that fills a named place on a host page."
  @type panel :: %{app: atom(), place: atom(), component: module()}

  @typedoc "A setting a present app brings, with its current value."
  @type setting :: %{app: atom(), key: atom(), label: String.t(), value: term()}

  @doc """
  Returns every registration the configuration holds, whether or not its app is in the release.
  """
  @spec registered() :: [{atom(), registration()}]
  def registered, do: Application.get_env(:rookery, :apps, [])

  @doc "Returns the registrations of the apps in the running release."
  @spec present() :: [{atom(), registration()}]
  def present, do: Enum.filter(registered(), fn {app, _registration} -> present?(app) end)

  @doc """
  Returns true while `app` is loaded. In a release every app the release carries is loaded at
  boot, so this means the app is in the build.
  """
  @spec present?(atom()) :: boolean()
  def present?(app) when is_atom(app), do: Application.spec(app, :vsn) != nil

  @doc "Returns the links present apps bring to `place`, in registration order."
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
  Returns the panels that fill `place`, in registration order, leaving out any whose component
  is not in the running release.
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
  Returns the module an app in the running release provides under `name`, or nil when none does,
  so the host calls it or does without.

  Raises `ArgumentError`, naming each app and module, when more than one registration provides
  `name`, whether or not those apps are in the release, so the clash shows in every build.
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
  Returns the module to call at the point `name` the host declares: the provider an app in the
  running release registers, else the point's stand-in.

  Raises `ArgumentError` when the host declares no point `name`, when the point takes several
  providers (use `providers/1`), or when it is required and no app in the release fills it, which
  `Rookery.Point.check!/1` refuses at start.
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
  Returns every module the apps in the running release provide at the point `name`, which the
  host declares with `many: true`, in registration order, or `[]` when none does.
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
  Returns the scheduled jobs present apps register, as Oban crontab entries (`{expression,
  worker}` or `{expression, worker, opts}`), leaving out any whose worker is not in the running
  release. Add them to the host's Oban cron plugin's `:crontab` before Oban starts.
  """
  @spec jobs() :: [{String.t(), module()} | {String.t(), module(), keyword()}]
  def jobs do
    for {_app, registration} <- registered(),
        entry <- Keyword.get(registration, :jobs, []),
        in_release?(elem(entry, 1)),
        do: entry
  end

  @doc """
  Returns, for `repo`, the migrations folder of each present app that names it, as a full path
  inside that app. Run the host's own migrations first, then these, with
  `Ecto.Migrator.run(repo, path, :up, all: true)`.
  """
  @spec migrations(module()) :: [String.t()]
  def migrations(repo) when is_atom(repo) do
    for {app, registration} <- registered(),
        present?(app),
        {^repo, path} <- Keyword.get(registration, :migrations, []),
        do: Application.app_dir(app, path)
  end

  @doc """
  Loads every registered app the release carries, for a task that runs without starting the
  release (such as a migration step run with `eval`), so `present?/1` sees them.
  """
  @spec load_registered() :: :ok
  def load_registered do
    _ = Application.load(:rookery)

    for {app, _registration} <- registered() do
      _ = Application.load(app)
    end

    :ok
  end

  @doc "Returns the settings present apps bring, each with its current value."
  @spec settings() :: [setting()]
  def settings do
    for {app, registration} <- present(),
        {key, label, default} <- Keyword.get(registration, :settings, []),
        do: %{app: app, key: key, label: label, value: Application.get_env(app, key, default)}
  end
end
