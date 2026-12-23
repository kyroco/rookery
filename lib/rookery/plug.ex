if Code.ensure_loaded?(Plug) do
  defmodule Rookery.Plug do
    @moduledoc """
    Gives a 404 (not found) response for a page or route whose app isn't in the running release.

    The host's router has the pages and routes of every registered app, because it's compiled once for
    all releases. In a release without one of those apps, the page's module doesn't exist, and opening
    the page would crash. This plug runs first and answers with a 404 instead.

    You don't need to add it yourself. `Rookery.Router` puts it in front of everything it adds to the
    router.
    """

    @behaviour Plug

    import Plug.Conn

    @impl Plug
    def init(opts), do: opts

    @impl Plug
    def call(%Plug.Conn{private: %{rookery_module: module}} = conn, _opts) do
      if Rookery.in_release?(module), do: conn, else: not_found(conn)
    end

    def call(%Plug.Conn{private: %{phoenix_live_view: route}} = conn, _opts) do
      if Rookery.in_release?(elem(route, 0)), do: conn, else: not_found(conn)
    end

    def call(conn, _opts), do: conn

    defp not_found(conn) do
      conn
      |> put_resp_content_type("text/plain")
      |> send_resp(404, "Not Found")
      |> halt()
    end
  end
end
