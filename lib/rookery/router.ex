defmodule Rookery.Router do
  @moduledoc """
  Adds the pages and routes of every registered app to the host's router.

  Call `rookery_pages/1` inside the `live_session` where the pages belong, and `rookery_routes/1`
  inside the scope where the controller routes belong:

      import Rookery.Router, only: [rookery_pages: 1, rookery_routes: 1]

      scope "/" do
        pipe_through :browser

        live_session :main, on_mount: [MyAppWeb.RequireSignIn] do
          live "/account", MyAppWeb.AccountLive
          rookery_pages(:main)
        end

        rookery_routes(:main)
      end

  The router gets the pages and routes of all registered apps, because it's compiled once for every
  release. When someone opens a page whose app isn't in the running release, `Rookery.Plug` gives a
  404 response.

  The host is compiled before the other apps, so their page and controller modules don't exist yet
  at that point. These macros tell the compiler to expect them, so you don't get warnings about
  missing modules and a build with `--warnings-as-errors` still passes.

  The router reads the registrations while it's being compiled. If you change a registration and a
  new page or route doesn't show up, run `mix compile --force`.
  """

  @doc """
  Adds the controller routes that apps registered for `scope`.

  Call it inside one of the host's own `scope` blocks. A request goes through that scope's pipeline
  first, so whatever the host checks there also protects these routes. When the route's app isn't in
  the running release, `Rookery.Plug` gives a 404 response.
  """
  defmacro rookery_routes(scope) when is_atom(scope) do
    routes =
      for {_app, registration} <- Rookery.registered(),
          {^scope, verb, path, controller, action} <- Keyword.get(registration, :routes, []),
          do: {verb, path, controller, action}

    written =
      for {verb, path, controller, action} <- routes do
        {verb, [],
         [path, controller, action, [private: Macro.escape(%{rookery_module: controller})]]}
      end

    quote do
      @compile {:no_warn_undefined, unquote(routes |> Enum.map(&elem(&1, 2)) |> Enum.uniq())}

      scope "/", alias: false do
        pipe_through(Rookery.Plug)
        unquote_splicing(written)
      end
    end
  end

  @doc """
  Adds the pages that apps registered for `live_session`.

  Call it inside the host's `live_session` with the same name. The pages then go through the same
  sign-in checks as the host's other pages in it, and people can move between all of them without the
  browser loading a new page.
  """
  defmacro rookery_pages(live_session) when is_atom(live_session) do
    pages =
      for {_app, registration} <- Rookery.registered(),
          page <- Keyword.get(registration, :pages, []),
          elem(page, 0) == live_session,
          do: page_route(page)

    routes =
      for {path, live_view, action} <- pages do
        if action,
          do: quote(do: live(unquote(path), unquote(live_view), unquote(action))),
          else: quote(do: live(unquote(path), unquote(live_view)))
      end

    quote do
      @compile {:no_warn_undefined, unquote(Enum.map(pages, &elem(&1, 1)) |> Enum.uniq())}

      scope "/", alias: false do
        pipe_through(Rookery.Plug)
        unquote_splicing(routes)
      end
    end
  end

  # A page is {live_session, path, live_view}, or {live_session, path, live_view, action} for a
  # page that opens with that live action, as Phoenix's own `live/3` takes it.
  defp page_route({_live_session, path, live_view}), do: {path, live_view, nil}

  defp page_route({_live_session, path, live_view, action}) when is_atom(action),
    do: {path, live_view, action}
end
