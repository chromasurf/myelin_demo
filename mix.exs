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

  # What lets the running server pick up a compile that happened outside it —
  # `mix compile` in another shell, or the editor's. Without it the reloader only
  # sees its own builds and a change made elsewhere never arrives.
  #
  # The host dev server and nothing else. Mix starts its listeners from
  # `deps.loadpaths`, which nerves_bootstrap runs before the dependencies of a
  # fresh target build directory have been compiled — so naming a module that
  # lives in a dependency stops `mix firmware` with "Phoenix.CodeReloader ... was
  # given as a child to a supervisor but it does not exist".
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

      # Host tooling: these run on the build machine, so no `targets:` — they are
      # needed with MIX_TARGET set too, when the release step builds the assets.
      {:esbuild, "~> 0.10", runtime: false},
      {:tailwind, "~> 0.5", runtime: false},

      # Nerves
      {:nerves, "~> 1.15", runtime: false},
      {:shoehorn, "~> 0.9"},
      {:toolshed, "~> 0.5"},

      # RingLogger is still a Logger *backend*, and Elixir 1.20 moved those out of
      # core, so :logger_backends has to come along to host one at all. It only
      # supplies the machinery, though — it never reads `config :logger, backends:`,
      # so nothing is attached until someone calls `LoggerBackends.add/1`. That is
      # `MyelinDemo.Application.add_ring_logger/1`; configuration alone leaves
      # `RingLogger.next()` empty. Target only: the host keeps the console handler.
      {:ring_logger, "~> 0.11", targets: @all_targets},
      {:logger_backends, "~> 1.0", targets: @all_targets},
      {:muontrap, "~> 1.8", targets: @all_targets},
      {:nerves_runtime, "~> 0.13", targets: @all_targets},
      {:nerves_pack, "~> 0.7", targets: @all_targets},
      {:reterminal_dm_cm4,
       github: "chromasurf/reterminal_dm_cm4",
       tag: "v1.2.5",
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
      # The line that decides whether this firmware can run at all, and it has to
      # be *here* rather than in a step.
      #
      # `Nerves.Release.init/1` sets the same option — but it runs as a release
      # step, and `Mix.Release.from_config!/3` has already read `:include_erts`
      # and resolved `:erts_source` from it by the time any step is called.
      # `:erts_source` is not among the fields a step may modify, so the later
      # assignment is read by nobody. Without the option here the default of
      # `true` wins, which means the *host's* ERTS: a release full of Mach-O
      # binaries that the target's kernel refuses as ENOEXEC, whereupon busybox
      # tries to read beam.smp as a shell script and erlinit reboots. The whole
      # failure is one line on the console —
      # `erlexec: line 1: syntax error: unexpected "("` — and only if the console
      # is somewhere you can see it.
      #
      # `Nerves.Release.erts/0` answers with $ERTS_DIR under a MIX_TARGET build
      # and `true` on the host, so this stays correct for both.
      include_erts: &Nerves.Release.erts/0,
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
