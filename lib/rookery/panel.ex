if Code.ensure_loaded?(Phoenix.Component) do
  defmodule Rookery.Panel do
    @moduledoc """
    Shows panels from other apps on the host's pages.

    A panel is a piece of a page that an app provides. The host marks where panels can go, gives that
    spot a name, and passes along whatever the panels will need:

        <Rookery.Panel.place name={:account_page} context={%{account_id: @account_id}} />

    An app then registers a `Phoenix.LiveComponent` for that spot:

        config :rookery, :apps,
          reports: [panels: [{:account_page, Reports.AccountPanel}]]

    Because every panel is a live component, it keeps its own state and handles its own events. It
    receives two assigns: `:context`, which is the map the host passed, and `:place`, which is the
    name of the spot.

    If several apps register a panel for the same spot, all of them are shown. If no app in the
    running release has one, nothing is shown.
    """

    use Phoenix.Component

    @doc "Shows every panel that was registered for the spot called `name`."
    attr :name, :atom,
      required: true,
      doc: "the name of the spot, which is the name apps use in their registrations"

    attr :context, :map, default: %{}, doc: "a map with whatever the panels need from the host"

    def place(assigns) do
      assigns = assign(assigns, :panels, Rookery.panels(assigns.name))

      ~H"""
      <.live_component
        :for={panel <- @panels}
        module={panel.component}
        id={"rookery-#{@name}-#{panel.app}"}
        place={@name}
        context={@context}
      />
      """
    end
  end
end
