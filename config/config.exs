import Config

# The kiosk browser is pointed here, so the port is load-bearing in two more
# places: `trusted_origins` below and the URL in `MyelinDemo.Kiosk`.
config :myelin_demo,
  url: "http://localhost:4000/",
  foreign_port: 4001

config :myelin_demo, MyelinDemoWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [formats: [html: MyelinDemoWeb.ErrorHTML], layout: false],
  pubsub_server: MyelinDemo.PubSub,
  live_view: [signing_salt: "myelin-demo"]

# Two esbuild profiles, and the difference between them is the point of this
# project. The page is bundled the way `phx.new` does it; the myelin script is
# bundled the way myelin's README says to.
config :esbuild,
  version: "0.25.0",
  myelin_demo: [
    args: ~w(js/app.js --bundle --target=es2020 --outdir=../priv/static/assets),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ],
  branding: [
    # --format=iife and deliberately no --global-name: the injector evaluates
    # each file as a plain script, so top-level import/export cannot work, and
    # --global-name would write to window — where the visited page could see it.
    #
    # No NODE_PATH either: a myelin script has no node_modules to reach into.
    # `ctx` is the wrapper's parameter, not a global, so esbuild leaves the free
    # reference alone.
    args: ~w(
      js/myelin/branding/branding.ts --bundle --format=iife --target=es2020
      --outfile=../priv/myelin/branding/build/branding.js
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

config :tailwind,
  version: "4.3.0",
  myelin_demo: [
    args: ~w(--input=css/app.css --output=../priv/static/assets/app.css),
    cd: Path.expand("../assets", __DIR__)
  ],
  branding: [
    args: ~w(
      --input=css/myelin_branding.css
      --output=../priv/myelin/branding/build/branding.css
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

config :phoenix, :json_library, Jason

# Same provider and version as the design system, so an icon name copied from
# there resolves to the same glyph here.
config :phx_icons,
  providers: %{"lucide" => {PhxIcons.Providers.Lucide, "0.469.0"}}

# Note there is no `config :logger, backends:` here. Elixir 1.20 moved backends
# out of core, so setting it without the :logger_backends dependency is silently
# ignored — the host keeps the default console handler, and target.exs pulls in
# RingLogger for the device.

# Two files, not one per target: Mix.target/0 is the target's own name
# (:reterminal_dm_cm4), so interpolating it would look for a config file named
# after the board.
if Mix.target() == :host do
  import_config "host.exs"
else
  import_config "target.exs"
end
