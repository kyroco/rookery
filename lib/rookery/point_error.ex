defmodule Rookery.PointError do
  @moduledoc """
  The error that `Rookery.Point.check!/1` raises when it finds something wrong with the points or
  with the modules that apps registered for them.

  The message lists every problem it found, so you can fix them all at once.
  """

  defexception [:problems]

  @impl true
  def message(%{problems: problems}) do
    "the points this release declares and the apps that fill them disagree:\n" <>
      Enum.map_join(problems, "\n", &("  * " <> &1))
  end
end
