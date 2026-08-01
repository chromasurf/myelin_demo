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
      deps: deps(),
      aliases: aliases(),
      releases: [{@app, release()}]
    ]
  end

  def cli do
    [preferred_targets: [run: :host, test: :host]]
  end

  def application do
    [
      mod: {MyelinDemo.Application, []},
      extra_applications: [:logger, :runtime_tools]
    ]
  end

  defp deps do
    [
      # The library under test. A path dependency, so a change to myelin is one
      # `mix firmware` away — which is the whole reason this project exists.
      {:myelin, path: "../myelin"},

      # Web
      {:phoenix, "~> 1.8"},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_html, "~> 4.3"},
      {:bandit, "~> 1.12"},
      {:jason, "~> 1.4"},
      {:plug, "~> 1.16"},
      # LiveViewTest parses rendered markup with it since 1.1.
      {:lazy_html, ">= 0.1.0", only: :test},
      # Icons, as in the design system. Compile-time: only the icons actually
      # referenced are bundled, and they end up inline in the markup — the
      # release carries no icon library and the panel fetches nothing.
      {:phx_icons, "~> 0.1"},

      # Host tooling: these run on the build machine, so no `targets:` — they are
      # needed with MIX_TARGET set too, when the release step builds the assets.
      {:esbuild, "~> 0.10", runtime: false},
      {:tailwind, "~> 0.5", runtime: false},

      # Nerves
      {:nerves, "~> 1.15", runtime: false},
      {:shoehorn, "~> 0.9"},
      {:toolshed, "~> 0.5"},

      # RingLogger is still a Logger *backend*, and Elixir 1.20 moved those out
      # of core — without :logger_backends the `backends: [RingLogger]` in
      # target.exs would be ignored and Cog's output would never reach
      # `RingLogger.next()`. Target only: the host keeps the console handler.
      {:ring_logger, "~> 0.11", targets: @all_targets},
      {:logger_backends, "~> 1.0", targets: @all_targets},
      {:muontrap, "~> 1.8", targets: @all_targets},
      {:nerves_runtime, "~> 0.13", targets: @all_targets},
      {:nerves_pack, "~> 0.7", targets: @all_targets},
      {:reterminal_dm_cm4,
       github: "chromasurf/reterminal_dm_cm4",
       tag: "v1.2.2",
       runtime: false,
       targets: :reterminal_dm_cm4}
    ]
  end

  # Starting :nerves_bootstrap is what adds the Nerves aliases to the project
  # config — without it `mix firmware` cannot compile a toolchain and stops with
  # "requires nerves_bootstrap to be started". Only when MIX_TARGET is set, so
  # host builds and `mix test` are untouched.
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
        # The script stays unminified on purpose. myelin's README recommends it
        # for debugging: in a minified bundle everything is on line 1, and the
        # injector's wrapper prologue shares that line, so columns are shifted
        # by its length. Unminified, a stack trace still points somewhere.
        "esbuild branding",
        "tailwind branding",
        "phx.digest"
      ]
    ]
  end

  defp release do
    [
      overwrite: true,
      # `mix firmware` cannot be wrapped in an alias — Nerves' own task is called
      # that — so the assets are built as the first release step instead.
      steps: [&build_assets/1, &Nerves.Release.init/1, :assemble],
      strip_beams: Mix.env() == :prod or [keep: ["Docs"]]
    ]
  end

  defp build_assets(release) do
    Mix.Task.run("assets.deploy")
    release
  end
end
