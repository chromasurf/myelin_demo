defmodule MyelinDemoWeb.ErrorHTML do
  @moduledoc """
  The status message and nothing else. A test firmware has no use for error pages
  worth designing.
  """

  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
