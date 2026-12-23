# Rookery

Rookery is for Phoenix umbrella projects where some of the apps are optional. Each app says once what it adds to your main web app, such as its pages, its menu links and its settings. Your main web app then picks all of that up without ever mentioning the app by name.

This helps when you ship the same code in more than one version. Say your project has a reports app that you want in the version you host yourself, but not in the version you hand to customers. You include the reports app in the first release and leave it out of the second. In the first one, the reports pages, links and settings are all there. In the second one they're gone, and anyone who opens `/reports` gets a 404 (not found) response instead of a crash.

Rookery is still below version 1.0, so parts of it may change from one version to the next. It was called Roost up to version 0.8.0, and the [changelog](CHANGELOG.md) explains how to move to the new name.

## Words this guide uses

- The **host** is your main web app, the one with the Phoenix router.
- An **app** is any other app in the umbrella that adds something to the host.
- A **registration** is the small config file where an app lists what it adds.
- A **release** is the packaged build that `mix release` makes and that you run on a server.

## Installation

Add Rookery to the dependencies in the host's `mix.exs`:

```elixir
def deps do
  [
    {:rookery, "~> 0.9.0"}
  ]
end
```

## Getting started

These five steps take a reports app and make its page, its menu link and its setting show up in the host.

### 1. Write the app's registration

Create a file called `rookery.exs` in the app's own folder, for example `apps/reports/rookery.exs`. It's a normal Elixir config file:

```elixir
import Config

config :rookery, :apps,
  reports: [
    pages: [{:main, "/reports", Reports.IndexLive}],
    links: [{:sidebar, "Reports", "/reports"}],
    settings: [{:report_limit, "Reports kept per account", 100}]
  ]
```

This adds one page, one link and one setting. The page goes into the router's `live_session` named `:main`. The link goes into a part of the host that the host calls `:sidebar`. The setting is shown as "Reports kept per account" and starts at 100. An app can add more than these three, and [What an app can add](#what-an-app-can-add) covers all of it.

### 2. Load the registrations

Add this to the umbrella's `config/config.exs`. It loads the `rookery.exs` file of every app, so you don't have to come back and change it when you add another app.

```elixir
for registration <- Path.wildcard(Path.expand("../apps/*/rookery.exs", __DIR__)) do
  import_config registration
end
```

### 3. Add the pages to the host's router

Call `rookery_pages/1` inside the `live_session` where the pages belong:

```elixir
import Rookery.Router, only: [rookery_pages: 1]

live_session :main, on_mount: [MyAppWeb.RequireSignIn] do
  live "/account", MyAppWeb.AccountLive
  rookery_pages(:main)
end
```

The app's pages are now part of the host's own `live_session`. They go through the same sign-in check as the host's other pages, and people can move between all of them without the browser loading a new page.

### 4. Show the links and settings

The host decides what a link looks like and where it goes. `Rookery.links/1` returns the links for one part of the host, and only from apps that are in the running release:

```heex
<.link :for={link <- Rookery.links(:sidebar)} navigate={link.path}>{link.label}</.link>
```

`Rookery.settings/0` does the same for settings, and gives you the current value of each one:

```heex
<dl>
  <%= for setting <- Rookery.settings() do %>
    <dt>{setting.label}</dt>
    <dd>{setting.value}</dd>
  <% end %>
</dl>
```

### 5. Choose which apps go into each release

The host doesn't depend on the other apps, so a release only includes an app when you list it. In this example the `hosted` release has the reports app and the `customer` release doesn't:

```elixir
releases: [
  hosted: [applications: [my_app_web: :permanent, reports: :permanent]],
  customer: [applications: [my_app_web: :permanent]]
]
```

You don't need to change anything else to leave the app out. Everything it registered is missing from the `customer` release.

## What an app can add

### Pages

```elixir
pages: [{:main, "/reports", Reports.IndexLive}]
```

A page has the name of the host's `live_session` it belongs to, its path, and its LiveView module. When one module serves several paths, you can add a live action as a fourth value, the same way you would with `live/3` in a Phoenix router:

```elixir
pages: [
  {:main, "/reports", Reports.IndexLive, :index},
  {:main, "/reports/new", Reports.IndexLive, :new}
]
```

### Controller routes

Some paths aren't LiveView pages, such as a file download or a form that posts to a controller. An app registers those as routes:

```elixir
routes: [{:main, :get, "/reports/export", Reports.ExportController, :show}]
```

The first value is a name the host picks. The host uses the same name when it calls `rookery_routes/1` in its router:

```elixir
import Rookery.Router, only: [rookery_routes: 1]

scope "/" do
  pipe_through :browser
  rookery_routes(:main)
end
```

A request for one of these routes goes through the host's pipeline first, so whatever the host checks there also protects the app's routes. If the app isn't in the release, the answer is a 404.

### Links

```elixir
links: [{:sidebar, "Reports", "/reports"}]
```

A link has the part of the host it belongs in, its label and its path. If the host needs to know more to draw it, such as which icon to use, add a list of options as a fourth value:

```elixir
links: [{:sidebar, "Reports", "/reports", icon: "chart"}]
```

Rookery doesn't do anything with these options. It passes them to the host, which can read them from `link.opts`. A link without options has an empty list there.

### Settings

```elixir
settings: [{:report_limit, "Reports kept per account", 100}]
```

A setting has a key, a label and a default value. Rookery looks for the current value in the app's own configuration, for example `config :reports, report_limit: 500`, and uses the default when there isn't one.

### Panels on the host's pages

A panel is a piece of a host page that an app provides. The host marks where panels can go, gives that spot a name, and passes along whatever the panels will need:

```heex
<Rookery.Panel.place name={:account_page} context={%{account_id: @account_id}} />
```

The app registers a `Phoenix.LiveComponent` for that spot:

```elixir
panels: [{:account_page, Reports.AccountPanel}]
```

Because every panel is a live component, it keeps its own state and handles its own events. It receives two assigns: `:context`, which is the map the host passed, and `:place`, which is the name of the spot. If several apps register a panel for the same spot, all of them are shown. If none do, nothing is shown.

### Scheduled jobs

If your project uses Oban, an app can register its scheduled jobs in the format Oban uses for its crontab:

```elixir
jobs: [{"0 3 * * *", Reports.NightlyWorker}]
```

The host adds the result of `Rookery.jobs()` to the `:crontab` option of Oban's cron plugin before it starts Oban. Jobs that belong to an app outside the release are left out.

### Database migrations

An app can keep its own migrations folder. It registers the folder along with the repo the migrations are for:

```elixir
migrations: [{MyApp.Repo, "priv/repo/migrations"}]
```

The host runs its own migrations first, and then the ones from each app:

```elixir
Rookery.load_registered()

for path <- Rookery.migrations(MyApp.Repo) do
  Ecto.Migrator.run(MyApp.Repo, path, :up, all: true)
end
```

The call to `Rookery.load_registered/0` matters here. Migrations usually run before the release has started, when the apps aren't loaded yet, and without that call Rookery would think that none of them are there.

Rookery doesn't depend on Oban or on Ecto. It hands the jobs and the migration folders to the host, and the host is the one that runs them.

### Modules the host can call

Sometimes the host needs an app to do some work and return an answer. The app registers a module under a name that the host knows:

```elixir
provides: [{:report_builder, Reports.Builder}]
```

The host asks for that name. It gets the module back, or `nil` when no app in the release has registered one:

```elixir
case Rookery.provider(:report_builder) do
  nil -> {:error, :no_reports}
  builder -> builder.build(account)
end
```

Only one app can register a given name this way. If two apps register the same one, `Rookery.provider/1` raises an `ArgumentError` that names them both. It does this even when only one of the two apps is in the release, so you find the mistake whichever release you're working with.

## Checking the modules when the host starts

With `Rookery.provider/1`, nothing checks that the app's module has the functions the host is going to call, and the host has to handle `nil` every time. If you want to be sure of both, the host can declare the names it calls ahead of time. Rookery calls each of these names a **point**.

```elixir
config :rookery, :points,
  report_builder: [behaviour: MyHost.ReportBuilder, stand_in: MyHost.ReportBuilder.None],
  payments: [behaviour: MyHost.Payments, required: true],
  account_deleted: [behaviour: MyHost.AccountDeleted, many: true]
```

Every point has a behaviour, which is Elixir's way of listing the functions a module must have. After that, you say what should happen when no app in the release registers a module for the point:

- With `stand_in`, a module of the host's own answers instead. In the example, `MyHost.ReportBuilder.None` could return an error that says there are no reports.
- With `required: true`, the check described below fails, so the host doesn't start without that app.
- With `many: true`, any number of apps can register a module, including none.

The app's module says which behaviour it follows, so the compiler warns you when a function is missing:

```elixir
defmodule Reports.Builder do
  @behaviour MyHost.ReportBuilder

  @impl true
  def build(account), do: ...
end
```

The host can now call the point without checking for `nil`. For a point with `many: true`, it goes through all of the modules:

```elixir
Rookery.point(:report_builder).build(account)

for module <- Rookery.providers(:account_deleted) do
  module.deleted(account_id)
end
```

To have everything checked, call `Rookery.Point.check!()` when the host starts. It raises a `Rookery.PointError` that lists every problem it found, so you can fix them all at once. These are the problems it looks for:

- An app registered a name that the host never declared.
- An app's module isn't loaded, doesn't say which behaviour it follows, or is missing one of the functions.
- Two apps registered a module for a point that only takes one.
- A stand-in isn't loaded or is missing one of the functions.
- A required point has no app in the release.
- A point was declared with a behaviour that doesn't exist, with both a stand-in and `required: true`, or with nothing that says what to do when no app is there.

If an app already registers a name and you haven't declared it in the host yet, you can let it through for now with `Rookery.Point.check!(allow_undeclared: [:that_name])`.

## Things that may surprise you

**Run your tests from the top of the umbrella.** If you run them from inside the host's folder, the other apps aren't loaded, and Rookery treats them as if they weren't in the release. That's because it decides whether an app is there by checking whether it's loaded. A release loads all of its apps when it starts, so this only comes up in development and in tests.

**If a new page or route doesn't show up, run `mix compile --force`.** The host's router reads the registrations while it's being compiled, so it has to be compiled again after they change. Mix normally notices the change by itself.

**The host is compiled before the other apps.** The page and controller modules don't exist yet at that point, which would normally give you warnings about missing modules. Rookery tells the compiler to expect them, so a build with `--warnings-as-errors` still passes.

## Using Rookery without Phoenix

Phoenix, Phoenix LiveView and Plug are optional dependencies. If your host only uses Rookery for jobs and migrations, you don't need to install them. `Rookery.Panel` and `Rookery.Plug` won't be available, and everything that doesn't need Phoenix works the same.

## License

Rookery is released under the Apache License 2.0. The full text is in the [LICENSE](LICENSE) file.
