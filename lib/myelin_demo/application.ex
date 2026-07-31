defmodule MyelinDemo.Application do
  @moduledoc false
  use Application

  # Resolved at compile time: Mix is not around inside a release.
  @target Mix.target()

  @impl true
  def start(_type, _args) do
    children =
      [
        {Phoenix.PubSub, name: MyelinDemo.PubSub},
        MyelinDemo.EventLog,
        # The endpoint comes before the kiosk on purpose. Bandit binds its socket
        # while starting, so by the time Cog is launched port 4000 is already
        # accepting — Cog has no retry of its own and would otherwise show its
        # own error page and stay on it.
        MyelinDemoWeb.Endpoint
      ] ++ foreign_page() ++ children(@target)

    Supervisor.start_link(children, strategy: :one_for_one, name: MyelinDemo.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    MyelinDemoWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  # Tied to the same switch as the endpoint's, so `MIX_ENV=test` does not try to
  # bind 4001 while a test run is in progress.
  defp foreign_page do
    if Application.get_env(:myelin_demo, MyelinDemoWeb.Endpoint)[:server] do
      [MyelinDemo.ForeignPage]
    else
      []
    end
  end

  # Public, not private, and that is load-bearing: with `defp` the compiler sees
  # @target resolved to one value and warns that the other clause is unreachable,
  # which `--warnings-as-errors` then turns into a failed build.
  def children(:host), do: []
  def children(_target), do: [MyelinDemo.Kiosk]
end
