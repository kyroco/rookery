defmodule Rookery.Test.PresentLive do
  @moduledoc false
  use Phoenix.LiveView

  @impl Phoenix.LiveView
  def render(assigns),
    do: ~H"<p id='present-page'>A page an app brings, as {@live_action || :index}</p>"
end

defmodule Rookery.Test.PresentPanel do
  @moduledoc false
  use Phoenix.LiveComponent

  @impl Phoenix.LiveComponent
  def render(assigns) do
    ~H"""
    <div id="present-panel">A panel for {@context.who} (in {@place})</div>
    """
  end
end

defmodule Rookery.Test.HostLive do
  @moduledoc false
  use Phoenix.LiveView

  @impl Phoenix.LiveView
  def render(assigns) do
    ~H"""
    <p id="host-page">The host's own page</p>
    <div id="top"><Rookery.Panel.place name={:host_top} context={%{who: "Ada"}} /></div>
    <div id="bottom"><Rookery.Panel.place name={:host_bottom} /></div>
    <div id="unused"><Rookery.Panel.place name={:nobody_fills_this} /></div>
    """
  end
end

defmodule Rookery.Test.PresentController do
  @moduledoc false
  use Phoenix.Controller, formats: [:html]

  def show(conn, _params), do: Plug.Conn.send_resp(conn, 200, "A route an app brings")
  def create(conn, _params), do: Plug.Conn.send_resp(conn, 201, "Made by a route an app brings")
end

defmodule Rookery.Test.Router do
  @moduledoc false
  use Phoenix.Router

  import Phoenix.LiveView.Router
  import Rookery.Router, only: [rookery_pages: 1, rookery_routes: 1]

  pipeline :browser do
    plug :fetch_session
  end

  scope "/" do
    pipe_through :browser

    live_session :main do
      live "/host", Rookery.Test.HostLive
      rookery_pages(:main)
    end

    get "/host-route", Rookery.Test.PresentController, :show
    rookery_routes(:main)
  end
end

defmodule Rookery.Test.Endpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :rookery

  plug Plug.Session, store: :cookie, key: "_rookery_test", signing_salt: "rookery-test-session"
  plug Rookery.Test.Router
end
