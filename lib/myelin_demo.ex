defmodule MyelinDemo do
  @moduledoc """
  Convenience for an IEx session on the device.

  Everything here is a shortcut to something readable elsewhere — the point is
  having it at hand over SSH while looking at a panel.
  """

  @doc """
  What the firmware handed to Cog, and whether the extension is there at all.

      iex> MyelinDemo.status()
  """
  def status do
    %{
      available?: Myelin.available?(),
      extension: Myelin.extension_path(),
      search_path: MyelinDemo.Scripts.search_path(),
      config: Myelin.config(),
      cog_args: MyelinDemo.Kiosk.cog_args(),
      cog_env: MyelinDemo.Kiosk.cog_env()
    }
  end

  @doc "Restart Cog so it re-reads manifests and configuration."
  def restart_cog, do: MyelinDemo.Kiosk.restart_cog()

  @doc "Switch a script on or off, then restart Cog."
  def script(id, enabled?) when is_binary(id) and is_boolean(enabled?) do
    MyelinDemo.Scripts.enable(id, enabled?)
    MyelinDemo.Kiosk.restart_cog()
    MyelinDemo.Scripts.configured()
  end

  @doc "Everything on the search path, and whether it is switched on."
  def scripts do
    Enum.map(MyelinDemo.Scripts.available(), fn script ->
      Map.put(script, :enabled, MyelinDemo.Scripts.enabled?(script.id))
    end)
  end

  @doc "The `myelin:*` events scripts have pushed, newest first."
  def events, do: MyelinDemo.EventLog.entries()
end
