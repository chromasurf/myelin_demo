import Config

config :myelin_demo,
  url: "http://localhost:4000/",
  foreign_port: 4001

config :myelin_demo, MyelinDemoWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [formats: [html: MyelinDemoWeb.ErrorHTML], layout: false],
  pubsub_server: MyelinDemo.PubSub,
  live_view: [signing_salt: "myelin-demo"]

config :esbuild,
  version: "0.25.0",
  myelin_demo: [
    args: ~w(js/app.js --bundle --target=es2020 --outdir=../priv/static/assets),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ],
  branding: [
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

if Mix.target() == :host do
  import_config "host.exs"
else
  import_config "target.exs"
end
