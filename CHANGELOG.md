# Changelog

## 0.9.0

The library is now called Rookery. It was called Roost up to version 0.8.0, and it had to change because a different library has the name Roost on hex.pm. The documentation was also rewritten to be easier to read. The code works the same as it did in 0.8.0.

To move from Roost to Rookery, make these changes in your project:

- In `mix.exs`, replace the `:roost` dependency with `{:rookery, "~> 0.9.0"}`.
- In your config, replace `config :roost` with `config :rookery`.
- Rename each app's `roost.exs` file to `rookery.exs`, and change the line in `config/config.exs` that loads those files.
- In your router, replace `roost_pages` with `rookery_pages` and `roost_routes` with `rookery_routes`.
- Everywhere else, replace the `Roost` module name with `Rookery`, for example `Roost.links/1` with `Rookery.links/1`.

The entries below are about versions that were released as Roost, so they use the old names.

## 0.8.0

The host can now declare the names it calls, which are called points. For each point, the host says which behaviour the app's module must follow and what should happen when no app in the release has registered one. It can name a stand-in module, or mark the point as required, or allow several apps to register a module.

- `Roost.point/1` returns the app's module for a point, or the stand-in when no app in the release has one.
- `Roost.providers/1` returns all of the modules for a point that allows several.
- `Roost.Point.check!/1` checks every point and every registered module when the host starts. If something is wrong, it raises a `Roost.PointError` that lists all of the problems.

`Roost.provider/1` works the same as before.

## 0.7.0

An app can now register a module under a name, and the host can call that module without knowing which app it came from. The app adds it to its registration with `provides`, and the host gets it from `Roost.provider/1`, which returns `nil` when no app in the release has registered that name. If two apps register the same name, it raises an `ArgumentError` that names them both.

## 0.6.0

A link can now have options, such as the name of an icon, that the host reads when it draws the link. Every link that `Roost.links/1` returns now has an `opts` list, which is empty when the link was registered without options. Links that are already registered don't need to change.

## 0.5.0

An app can now register controller routes, for paths that aren't LiveView pages. The host adds them to its router with `roost_routes/1`. A request goes through the host's own pipeline first, and gets a 404 response when the app isn't in the release.

## 0.4.0

A page can now have a live action, so that one LiveView module can serve several paths. Pages that are already registered don't need to change.

## 0.3.0

- An app can now register scheduled jobs for Oban. `Roost.jobs/0` returns the jobs of the apps in the release, and the host adds them to its schedule.
- An app can now register a folder of database migrations. `Roost.migrations/1` returns the folders for a repo, and the host runs them after its own migrations.
- `Roost.load_registered/0` loads the registered apps. It's for tasks that run without starting the release, such as running migrations.
- Phoenix, Phoenix LiveView and Plug are now optional. Without them, `Roost.Panel` and `Roost.Plug` aren't available, and the rest works the same.

## 0.2.0

An app can now add panels to the host's pages. The host marks a spot on a page with `Roost.Panel.place/1`, and an app registers a live component for that spot. When no app in the release has registered one, nothing is shown there. `Roost.panels/1` returns the panels for a spot.

## 0.1.0

This was the first version. An app could register its pages, links and settings in one config file.

- `roost_pages/1` adds the registered pages to the host's router.
- `Roost.Plug` gives a 404 response for a page whose app isn't in the release.
- `Roost.links/1` and `Roost.settings/0` return the links and settings of the apps in the release.
