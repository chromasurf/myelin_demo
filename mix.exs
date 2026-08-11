defmodule MyelinDemo.MixProject do
  use Mix.Project

  @app :myelin_demo
  @version "0.1.0"
  @all_targets [:reterminal_dm_cm4]

  def project do
    [
      app: @app,
      version: @version,
      # The target system ships Erlang/OTP 29, which needs Elixir 1.20 or later.
      elixir: "~> 1.20",
      archives: [nerves_bootstrap: "~> 1.12"],
      start_permanent: Mix.env() == :prod,
      build_embedded: true,
      listeners: listeners(),
      deps: deps(),
      aliases: aliases(),
      releases: [{@app, release()}]
    ]
  end

  def cli do
    [preferred_targets: [run: :host, test: :host]]
  end

  defp listeners do
    if Mix.env() == :dev and is_nil(System.get_env("MIX_TARGET")) do
      [Phoenix.CodeReloader]
    else
      []
    end
  end

  def application do
    [
      mod: {MyelinDemo.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  defp deps do
    [
      {:myelin, github: "chromasurf/myelin", tag: "v0.1.0"},
      {:phoenix, "~> 1.8"},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_html, "~> 4.3"},
      {:bandit, "~> 1.12"},
      {:jason, "~> 1.4"},
      {:plug, "~> 1.16"},
      {:esbuild, "~> 0.10", runtime: false},
      {:tailwind, "~> 0.5", runtime: false},

      # Nerves
      {:nerves, "~> 1.15", runtime: false},
      {:shoehorn, "~> 0.9"},
      {:toolshed, "~> 0.5"},
      {:ring_logger, "~> 0.11", targets: @all_targets},
      {:logger_backends, "~> 1.0", targets: @all_targets},
      {:muontrap, "~> 1.8", targets: @all_targets},
      {:nerves_runtime, "~> 0.13", targets: @all_targets},
      {:nerves_pack, "~> 0.7", targets: @all_targets},
      # Swap in the path dependency to build against an unreleased system while
      # working inside the chromasurf monorepo.
      # {:reterminal_dm_cm4,
      #  path: "../../systems/reterminal_dm_cm4", runtime: false, targets: :reterminal_dm_cm4}
      {:reterminal_dm_cm4,
       github: "chromasurf/reterminal_dm_cm4",
       tag: "v1.2.7",
       runtime: false,
       targets: :reterminal_dm_cm4}
    ]
  end

  defp bootstrap(args) do
    case System.fetch_env("MIX_TARGET") do
      {:ok, _target} -> Application.start(:nerves_bootstrap)
      :error -> :ok
    end

    Mix.Task.run("loadconfig", args)
  end

  defp aliases do
    [
      loadconfig: [&bootstrap/1],
      setup: ["deps.get", "assets.setup", "assets.build"],
      "assets.setup": ["esbuild.install --if-missing", "tailwind.install --if-missing"],
      "assets.build": [
        "esbuild myelin_demo",
        "tailwind myelin_demo",
        "esbuild branding",
        "tailwind branding"
      ],
      "assets.deploy": [
        "esbuild myelin_demo --minify",
        "tailwind myelin_demo --minify",
        "esbuild branding",
        "tailwind branding",
        "phx.digest"
      ]
    ]
  end

  defp release do
    [
      overwrite: true,
      include_erts: &Nerves.Release.erts/0,
      steps: [&build_assets/1, &Nerves.Release.init/1, :assemble],
      strip_beams: Mix.env() == :prod or [keep: ["Docs"]]
    ]
  end

  defp build_assets(release) do
    Mix.Task.run("assets.deploy")
    release
  end
end
